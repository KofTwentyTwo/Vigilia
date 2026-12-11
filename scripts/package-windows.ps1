<#
.SYNOPSIS
   Builds and packages the native Windows Setup wizard (Vigilia-<version>-Windows-Setup.exe)
   using Inno Setup 6, embedding the Rust vigilia-daemon and self-contained .NET 10 Direct3D 11
   Vigilia.scr/.exe screen saver with custom icons and native Add/Remove Programs integration.
.PARAMETER Version
   Release version tag (defaults to the version in daemon/Cargo.toml).
.PARAMETER OutputDir
   Destination directory for the installer executable and SHA256SUMS.txt (defaults to dist/).
.PARAMETER SkipTests
   Skip running cargo test and dotnet test prior to packaging.
.PARAMETER IncludePortableZip
   Also produce a portable .zip archive alongside the native Setup.exe installer.
.PARAMETER RequireSigning
   Fail if Azure Artifact Signing environment variables are missing instead of producing an unsigned build.
#>
[CmdletBinding()]
param(
   [string]$Version = "",
   [string]$OutputDir = "",
   [switch]$SkipTests,
   [switch]$IncludePortableZip,
   [switch]$RequireSigning
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($Version)) {
   $cargoToml = Get-Content (Join-Path $repoRoot "daemon\Cargo.toml") -Raw
   if ($cargoToml -match '(?m)^version\s*=\s*"([^"]+)"') {
      $Version = $Matches[1]
   }
   else {
      $Version = "0.2.0"
   }
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
   $OutputDir = Join-Path $repoRoot "dist"
}

$packageName = "vigilia-$Version-win-x64"
$stageDir = Join-Path $OutputDir $packageName
$setupExePath = Join-Path $OutputDir "Vigilia-$Version-Windows-Setup.exe"
$zipPath = Join-Path $OutputDir "$packageName.zip"
$binDir = Join-Path $stageDir "bin"
$saverDir = Join-Path $binDir "saver"

function Resolve-InnoSetupCompiler {
   if (-not [string]::IsNullOrWhiteSpace($env:ISCC_PATH) -and (Test-Path -LiteralPath $env:ISCC_PATH)) {
      return $env:ISCC_PATH
   }
   $cmd = Get-Command iscc -ErrorAction SilentlyContinue
   if ($cmd) { return $cmd.Source }
   $candidates = @(
      (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
      "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
      "C:\Program Files\Inno Setup 6\ISCC.exe"
   )
   foreach ($c in $candidates) {
      if (Test-Path -LiteralPath $c) { return $c }
   }
   $userMatch = Get-ChildItem "C:\Users\*\AppData\Local\Programs\Inno Setup 6\ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
   if ($userMatch) { return $userMatch.FullName }

   # Portable unprivileged fallback: fetch Tools.InnoSetup from NuGet into temp cache
   $innoVersion = "6.7.3"
   $cacheRoot = Join-Path ([IO.Path]::GetTempPath()) "vigilia-innosetup-$innoVersion"
   $cachedIscc = Join-Path $cacheRoot "tools\ISCC.exe"
   if (-not (Test-Path -LiteralPath $cachedIscc)) {
      Write-Host "Fetching portable Inno Setup $innoVersion from NuGet..." -ForegroundColor Cyan
      New-Item -ItemType Directory -Force -Path $cacheRoot | Out-Null
      $nupkgZip = Join-Path $cacheRoot "tools.innosetup.$innoVersion.zip"
      Invoke-WebRequest -Uri "https://api.nuget.org/v3-flatcontainer/tools.innosetup/$innoVersion/tools.innosetup.$innoVersion.nupkg" -OutFile $nupkgZip
      Expand-Archive -LiteralPath $nupkgZip -DestinationPath $cacheRoot -Force
      Remove-Item -LiteralPath $nupkgZip -Force -ErrorAction SilentlyContinue
   }
   if (Test-Path -LiteralPath $cachedIscc) { return $cachedIscc }
   return $null
}

<#
.SYNOPSIS
   Initializes Azure Artifact Signing (signtool + Microsoft.ArtifactSigning.Client dlib)
   when ARTIFACT_SIGNING_* environment variables are configured.
#>
function Initialize-ArtifactSigning {
   param([bool]$Required)

   $endpoint = $env:ARTIFACT_SIGNING_ENDPOINT
   $account = $env:ARTIFACT_SIGNING_ACCOUNT
   $profileName = $env:ARTIFACT_SIGNING_PROFILE
   $subject = $env:ARTIFACT_SIGNING_SUBJECT
   $hasAny = -not ([string]::IsNullOrWhiteSpace($endpoint) -and [string]::IsNullOrWhiteSpace($account) -and [string]::IsNullOrWhiteSpace($profileName))

   if (-not $hasAny) {
      if ($Required) {
         throw "Signing was required (-RequireSigning / REQUIRE_SIGNING=true) but ARTIFACT_SIGNING_* environment variables are not set."
      }
      return $null
   }

   foreach ($varName in @('ARTIFACT_SIGNING_ENDPOINT', 'ARTIFACT_SIGNING_ACCOUNT', 'ARTIFACT_SIGNING_PROFILE', 'ARTIFACT_SIGNING_SUBJECT')) {
      if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($varName))) {
         throw "Incomplete Azure Artifact Signing configuration: missing $varName."
      }
   }

   $signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin" -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\' } | Sort-Object FullName -Descending | Select-Object -First 1
   if (-not $signtool) {
      throw "x64 signtool.exe not found under Windows Kits."
   }

   $toolsDir = Join-Path ([IO.Path]::GetTempPath()) "vigilia-artifact-signing"
   New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
   $dlib = Get-ChildItem $toolsDir -Recurse -Filter Azure.CodeSigning.Dlib.dll -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\' } | Select-Object -First 1
   if (-not $dlib) {
      $nugetExe = Join-Path $toolsDir "nuget.exe"
      if (-not (Test-Path -LiteralPath $nugetExe)) {
         Invoke-WebRequest -Uri "https://dist.nuget.org/win-x86-commandline/v6.12.1/nuget.exe" -OutFile $nugetExe
      }
      & $nugetExe install Microsoft.ArtifactSigning.Client -x -OutputDirectory $toolsDir | Out-Null
      if ($LASTEXITCODE -ne 0) { throw "Failed to install Microsoft.ArtifactSigning.Client via nuget.exe" }
      $dlib = Get-ChildItem $toolsDir -Recurse -Filter Azure.CodeSigning.Dlib.dll |
         Where-Object { $_.FullName -match '\\x64\\' } | Select-Object -First 1
   }
   if (-not $dlib) {
      throw "Azure.CodeSigning.Dlib.dll (x64) not found after installing Microsoft.ArtifactSigning.Client."
   }

   $useCliCred = [string]::IsNullOrWhiteSpace($env:AZURE_CLIENT_SECRET)
   $excluded = @(
      'WorkloadIdentityCredential',
      'ManagedIdentityCredential',
      'SharedTokenCacheCredential',
      'VisualStudioCredential',
      'VisualStudioCodeCredential',
      'AzurePowerShellCredential',
      'AzureDeveloperCliCredential',
      'InteractiveBrowserCredential'
   )
   if (-not $useCliCred) {
      $excluded += 'AzureCliCredential'
   }

   $metadataPath = Join-Path $toolsDir "metadata.json"
   @{
      Endpoint = $endpoint
      CodeSigningAccountName = $account
      CertificateProfileName = $profileName
      ExcludeCredentials = $excluded
   } | ConvertTo-Json | Set-Content -LiteralPath $metadataPath -Encoding utf8

   return @{
      SignTool = $signtool.FullName
      Dlib = $dlib.FullName
      Metadata = $metadataPath
      Subject = $subject
   }
}

<#
.SYNOPSIS
   Signs a single executable/DLL with Azure Artifact Signing and verifies the timestamped Authenticode signature.
#>
function Invoke-SignAndVerifyFile {
   param(
      [Parameter(Mandatory)] [hashtable]$SigningContext,
      [Parameter(Mandatory)] [string]$FilePath
   )

   & $SigningContext.SignTool sign /fd SHA256 /tr "http://timestamp.acs.microsoft.com" /td SHA256 /dlib $SigningContext.Dlib /dmdf $SigningContext.Metadata $FilePath
   if ($LASTEXITCODE -ne 0) { throw "signtool sign failed for $FilePath (exit $LASTEXITCODE)" }

   & $SigningContext.SignTool verify /pa /all /v $FilePath | Out-Null
   if ($LASTEXITCODE -ne 0) { throw "signtool verify failed for $FilePath (exit $LASTEXITCODE)" }

   $sig = Get-AuthenticodeSignature -LiteralPath $FilePath
   if ($sig.Status -ne 'Valid' -or $null -eq $sig.TimeStamperCertificate -or $sig.SignerCertificate.Subject -notlike "*$($SigningContext.Subject)*") {
      throw "Authenticode verification failed for $FilePath (status=$($sig.Status), subject=$($sig.SignerCertificate.Subject))"
   }
   Write-Host "  Signed & verified: $(Split-Path -Leaf $FilePath)" -ForegroundColor Green
}

$isccPath = Resolve-InnoSetupCompiler
if (-not $isccPath) {
   throw "Inno Setup 6 (ISCC.exe) is required to build the native Windows Setup installer. Install via: winget install JRSoftware.InnoSetup"
}

Write-Host "=== Packaging Vigilia $Version for Windows (Native Setup.exe) ===" -ForegroundColor Cyan
Get-Process -Name "Vigilia*" -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -ne "vigilia-daemon" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
if (Test-Path $setupExePath) { Remove-Item $setupExePath -Force }
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
New-Item -ItemType Directory -Force -Path $saverDir | Out-Null

# Avoid lock if local repo daemon is running
$repoDaemonPath = (Join-Path $repoRoot "daemon\target\release\vigilia-daemon.exe")
$restartRepoDaemon = $false
foreach ($proc in (Get-Process -Name "vigilia-daemon" -ErrorAction SilentlyContinue)) {
   try {
      if ($proc.Path -eq $repoDaemonPath) {
         $restartRepoDaemon = $true
         Stop-Process -Id $proc.Id -Force
      }
   }
   catch {
      # Ignore inaccessible process paths
   }
}

$cargoPaths = @()
if (-not [string]::IsNullOrWhiteSpace($env:CARGO_HOME)) { $cargoPaths += (Join-Path $env:CARGO_HOME "bin") }
if (-not [string]::IsNullOrWhiteSpace($env:HOME)) { $cargoPaths += (Join-Path $env:HOME ".cargo\bin") }
if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) { $cargoPaths += (Join-Path $env:USERPROFILE ".cargo\bin") }
$validCargoPaths = $cargoPaths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique
if ($validCargoPaths) {
   $env:PATH = (($validCargoPaths -join ';') + ';' + $env:PATH)
}

Write-Host "[1/5] Building & verifying Rust vigilia-daemon (release)..." -ForegroundColor Cyan
Push-Location (Join-Path $repoRoot "daemon")
try {
   cargo fmt --check
   if ($LASTEXITCODE -ne 0) { throw "cargo fmt --check failed" }
   cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
   if ($LASTEXITCODE -ne 0) { throw "cargo clippy failed" }
   if (-not $SkipTests) {
      cargo test --locked
      if ($LASTEXITCODE -ne 0) { throw "cargo test failed" }
   }
   cargo build --release --locked
   if ($LASTEXITCODE -ne 0) { throw "cargo build --release failed" }
}
finally {
   dotnet build-server shutdown | Out-Null
   Pop-Location
}

Write-Host "[2/5] Testing & publishing self-contained Windows Vigilia (win-x64 Release)..." -ForegroundColor Cyan
Push-Location (Join-Path $repoRoot "windows")
try {
   dotnet restore Vigilia.slnx -p:Platform=x64 --locked-mode
   if ($LASTEXITCODE -ne 0) { throw "dotnet restore failed" }

   dotnet format Vigilia.slnx --verify-no-changes --no-restore --verbosity minimal
   if ($LASTEXITCODE -ne 0) { throw "dotnet format verification failed" }

   if (-not $SkipTests) {
      dotnet test Vigilia.slnx -c Release -p:Platform=x64 -p:Version=$Version -p:UseSharedCompilation=false -nr:false -warnaserror --no-restore --nologo
      if ($LASTEXITCODE -ne 0) { throw "dotnet test failed" }
   }

   dotnet publish src/Vigilia.Windows/Vigilia.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:Version=$Version -p:RestoreLockedMode=true -p:UseSharedCompilation=false -nr:false -warnaserror -o $saverDir --nologo
   if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed" }
}
finally {
   dotnet build-server shutdown | Out-Null
   Pop-Location
}

Write-Host "[3/5] Staging binaries, fonts, and validating HLSL shaders..." -ForegroundColor Cyan
Copy-Item $repoDaemonPath (Join-Path $binDir "vigilia-daemon.exe") -Force
$publishedExe = Join-Path $saverDir "Vigilia.exe"
$publishedScr = Join-Path $saverDir "Vigilia.scr"
Copy-Item $publishedExe $publishedScr -Force

$validateProc = Start-Process -FilePath $publishedExe -ArgumentList "--validate-shaders" -NoNewWindow -Wait -PassThru
if ($validateProc.ExitCode -ne 0) { throw "Published binary failed --validate-shaders (exit $($validateProc.ExitCode))" }

$requireSigningFlag = $RequireSigning.IsPresent -or ($env:REQUIRE_SIGNING -eq 'true') -or ($env:REQUIRE_SIGNING -eq '1')
$signingCtx = Initialize-ArtifactSigning -Required $requireSigningFlag

if ($signingCtx) {
   Write-Host "[3.5/5] Authenticode-signing owned Vigilia binaries via Azure Artifact Signing..." -ForegroundColor Cyan
   $ownedBinaries = @(
      (Join-Path $binDir "vigilia-daemon.exe"),
      $publishedExe,
      $publishedScr,
      (Join-Path $saverDir "Vigilia.dll"),
      (Join-Path $saverDir "Vigilia.Core.dll")
   )
   foreach ($binFile in $ownedBinaries) {
      if (Test-Path -LiteralPath $binFile) {
         Invoke-SignAndVerifyFile -SigningContext $signingCtx -FilePath $binFile
      }
   }
}

Write-Host "[4/5] Compiling native Windows Setup Wizard ($setupExePath)..." -ForegroundColor Cyan
$issPath = Join-Path $repoRoot "scripts\windows\vigilia-setup.iss"
& $isccPath "/DMyAppVersion=$Version" "/DStageDir=$stageDir" "/DOutputDir=$OutputDir" $issPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $setupExePath)) {
   throw "Inno Setup compilation failed (exit $LASTEXITCODE)"
}

if ($signingCtx) {
   Write-Host "[4.5/5] Authenticode-signing Windows Setup Wizard ($setupExePath)..." -ForegroundColor Cyan
   Invoke-SignAndVerifyFile -SigningContext $signingCtx -FilePath $setupExePath
}

$artifacts = @($setupExePath)
if ($IncludePortableZip) {
   Copy-Item (Join-Path $repoRoot "scripts\install-windows.ps1") (Join-Path $stageDir "Install-Vigilia.ps1") -Force
   Copy-Item (Join-Path $repoRoot "scripts\uninstall-windows.ps1") (Join-Path $stageDir "Uninstall-Vigilia.ps1") -Force
   Copy-Item (Join-Path $repoRoot "LICENSE") (Join-Path $stageDir "LICENSE") -Force
   Compress-Archive -Path $stageDir -DestinationPath $zipPath -CompressionLevel Optimal
   $artifacts += $zipPath
}

Write-Host "[5/5] Writing SHA-256 checksums..." -ForegroundColor Cyan
$checksumLines = foreach ($a in $artifacts) {
   $h = (Get-FileHash -Algorithm SHA256 -Path $a).Hash.ToLowerInvariant()
   "$h  $(Split-Path -Leaf $a)"
}
$checksumPath = Join-Path $OutputDir "SHA256SUMS.txt"
[System.IO.File]::WriteAllText($checksumPath, ($checksumLines -join "`n") + "`n")

if ($restartRepoDaemon -and (Test-Path $repoDaemonPath)) {
   Start-Process -FilePath $repoDaemonPath -WindowStyle Hidden
}

$setupSizeMb = [Math]::Round((Get-Item $setupExePath).Length / 1MB, 2)
Write-Host ""
Write-Host "Windows native installer ready!" -ForegroundColor Green
Write-Host "  Installer: $setupExePath ($setupSizeMb MB)"
Write-Host "  Checksums: $checksumPath"
