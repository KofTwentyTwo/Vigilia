<#
.SYNOPSIS
   Builds and packages a self-contained redistributable Windows release archive for Vigilia
   (Rust vigilia-daemon + self-contained .NET 10 Direct3D 11 Vigilia.scr/.exe + installers).
.PARAMETER Version
   Release version tag (defaults to the version in daemon/Cargo.toml).
.PARAMETER OutputDir
   Destination directory for staged files, zip archive, and SHA256SUMS.txt (defaults to dist/).
.PARAMETER SkipTests
   Skip running cargo test and dotnet test prior to packaging.
#>
[CmdletBinding()]
param(
   [string]$Version = "",
   [string]$OutputDir = "",
   [switch]$SkipTests
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($Version)) {
   $cargoToml = Get-Content (Join-Path $repoRoot "daemon\Cargo.toml") -Raw
   if ($cargoToml -match '(?m)^version\s*=\s*"([^"]+)"') {
      $Version = $Matches[1]
   }
   else {
      $Version = "0.1.0"
   }
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
   $OutputDir = Join-Path $repoRoot "dist"
}

$packageName = "vigilia-$Version-win-x64"
$stageDir = Join-Path $OutputDir $packageName
$zipPath = Join-Path $OutputDir "$packageName.zip"
$binDir = Join-Path $stageDir "bin"
$saverDir = Join-Path $binDir "saver"

Write-Host "=== Packaging $packageName ===" -ForegroundColor Cyan
Get-Process -Name "Vigilia*" -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -ne "vigilia-daemon" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
New-Item -ItemType Directory -Force -Path $saverDir | Out-Null

# Remember if a local repo daemon was running so we can avoid release exe lock and restart it afterward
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
   Pop-Location
}

Write-Host "[2/5] Testing & publishing self-contained Windows Vigilia (win-x64 Release)..." -ForegroundColor Cyan
Push-Location (Join-Path $repoRoot "windows")
try {
   dotnet format Vigilia.slnx --verify-no-changes --no-restore --verbosity minimal
   if ($LASTEXITCODE -ne 0) { throw "dotnet format verification failed" }

   if (-not $SkipTests) {
      dotnet test Vigilia.slnx -c Release -p:Platform=x64 -p:UseSharedCompilation=false -nr:false -warnaserror --nologo
      if ($LASTEXITCODE -ne 0) { throw "dotnet test failed" }
   }

   dotnet publish src/Vigilia.Windows/Vigilia.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:UseSharedCompilation=false -nr:false -warnaserror -o $saverDir --nologo
   if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed" }
}
finally {
   Pop-Location
}

Write-Host "[3/5] Staging binaries, fonts, and double-click installers..." -ForegroundColor Cyan
Copy-Item $repoDaemonPath (Join-Path $binDir "vigilia-daemon.exe") -Force
$publishedExe = Join-Path $saverDir "Vigilia.exe"
$publishedScr = Join-Path $saverDir "Vigilia.scr"
Copy-Item $publishedExe $publishedScr -Force

# Validate embedded HLSL shaders directly inside the published self-contained package
$validateProc = Start-Process -FilePath $publishedExe -ArgumentList "--validate-shaders" -NoNewWindow -Wait -PassThru
if ($validateProc.ExitCode -ne 0) { throw "Published binary failed --validate-shaders (exit $($validateProc.ExitCode))" }

Copy-Item (Join-Path $repoRoot "scripts\install-windows.ps1") (Join-Path $stageDir "Install-Vigilia.ps1") -Force
Copy-Item (Join-Path $repoRoot "scripts\uninstall-windows.ps1") (Join-Path $stageDir "Uninstall-Vigilia.ps1") -Force
Copy-Item (Join-Path $repoRoot "docs\INSTALL.md") (Join-Path $stageDir "INSTALL.md") -Force
Copy-Item (Join-Path $repoRoot "LICENSE") (Join-Path $stageDir "LICENSE") -Force

$installCmd = @(
   "@echo off"
   "setlocal"
   'set "PKG=%~dp0"'
   'where pwsh >NUL 2>&1 && (pwsh -NoProfile -ExecutionPolicy Bypass -File "%PKG%Install-Vigilia.ps1" -PrebuiltDir "%PKG%" -ActivateScreenSaver %*) || (powershell -NoProfile -ExecutionPolicy Bypass -File "%PKG%Install-Vigilia.ps1" -PrebuiltDir "%PKG%" -ActivateScreenSaver %*)'
   "pause"
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $stageDir "Install-Vigilia.cmd"), $installCmd + "`r`n")

$uninstallCmd = @(
   "@echo off"
   "setlocal"
   'set "PKG=%~dp0"'
   'where pwsh >NUL 2>&1 && (pwsh -NoProfile -ExecutionPolicy Bypass -File "%PKG%Uninstall-Vigilia.ps1" %*) || (powershell -NoProfile -ExecutionPolicy Bypass -File "%PKG%Uninstall-Vigilia.ps1" %*)'
   "pause"
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $stageDir "Uninstall-Vigilia.cmd"), $uninstallCmd + "`r`n")

$launchCmd = @(
   "@echo off"
   "setlocal"
   'set "PKG=%~dp0"'
   'tasklist /FI "IMAGENAME eq vigilia-daemon.exe" 2>NUL | find /I "vigilia-daemon.exe" >NUL'
   "if errorlevel 1 ("
   '   start "" /B "%PKG%bin\vigilia-daemon.exe"'
   "   timeout /t 2 /nobreak >NUL"
   ")"
   'start "" "%PKG%bin\saver\Vigilia.exe" --windowed %*'
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $stageDir "Launch-Vigilia.cmd"), $launchCmd + "`r`n")

$pkgReadme = @"
# Vigilia $Version (Windows x64 Self-Contained Package)

No .NET runtime or Administrator privileges are required.

## Quick Install

1. Double-click **Install-Vigilia.cmd** (or run `pwsh -ExecutionPolicy Bypass -File .\Install-Vigilia.ps1 -PrebuiltDir . -ActivateScreenSaver`).
2. Vigilia installs into `%LOCALAPPDATA%\Vigilia`, starts `vigilia-daemon.exe` at logon, registers `Vigilia.scr` as your Windows Screen Saver, and creates Start Menu shortcuts.

## Portable Preview (Without Installing)

- Double-click **Launch-Vigilia.cmd** to run the live daemon and windowed 3D view directly from this folder.
- Pass `--demo` (`Launch-Vigilia.cmd --demo`) to preview animated synthetic fleet telemetry.

## Uninstall

Double-click **Uninstall-Vigilia.cmd** (or run `pwsh -ExecutionPolicy Bypass -File .\Uninstall-Vigilia.ps1 -PurgeConfig`).

See **INSTALL.md** for Tailscale multi-machine pairing, `vigilia.toml`, and troubleshooting.
"@
[System.IO.File]::WriteAllText((Join-Path $stageDir "README.md"), $pkgReadme.Replace("`r`n", "`n"))

Write-Host "[4/5] Compressing release archive ($zipPath)..." -ForegroundColor Cyan
Compress-Archive -Path $stageDir -DestinationPath $zipPath -CompressionLevel Optimal

Write-Host "[5/5] Writing SHA-256 checksums..." -ForegroundColor Cyan
$hash = (Get-FileHash -Algorithm SHA256 -Path $zipPath).Hash.ToLowerInvariant()
$checksumLine = "$hash  $(Split-Path -Leaf $zipPath)"
$checksumPath = Join-Path $OutputDir "SHA256SUMS.txt"
[System.IO.File]::WriteAllText($checksumPath, "$checksumLine`n")

if ($restartRepoDaemon -and (Test-Path $repoDaemonPath)) {
   Start-Process -FilePath $repoDaemonPath -WindowStyle Hidden
}

$zipSizeMb = [Math]::Round((Get-Item $zipPath).Length / 1MB, 2)
Write-Host ""
Write-Host "Windows release package ready!" -ForegroundColor Green
Write-Host "  Archive:  $zipPath ($zipSizeMb MB)"
Write-Host "  SHA-256:  $hash"
Write-Host "  Staged:   $stageDir"
