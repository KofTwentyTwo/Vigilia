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
#>
[CmdletBinding()]
param(
   [string]$Version = "",
   [string]$OutputDir = "",
   [switch]$SkipTests,
   [switch]$IncludePortableZip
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
   $cmd = Get-Command iscc -ErrorAction SilentlyContinue
   if ($cmd) { return $cmd.Source }
   $candidates = @(
      (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
      "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
      "C:\Program Files\Inno Setup 6\ISCC.exe"
   )
   foreach ($c in $candidates) {
      if (Test-Path $c) { return $c }
   }
   return $null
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

$env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"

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

Write-Host "[4/5] Compiling native Windows Setup Wizard ($setupExePath)..." -ForegroundColor Cyan
$issPath = Join-Path $repoRoot "scripts\windows\vigilia-setup.iss"
& $isccPath "/DMyAppVersion=$Version" "/DStageDir=$stageDir" "/DOutputDir=$OutputDir" $issPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $setupExePath)) {
   throw "Inno Setup compilation failed (exit $LASTEXITCODE)"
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
