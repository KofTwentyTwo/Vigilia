<#
.SYNOPSIS
   Installs Vigilia (Rust telemetry daemon + native Windows Direct3D 11 screen saver)
   for the current user without requiring Administrator privileges.
.PARAMETER PrebuiltDir
   Optional path to an extracted Vigilia Windows release package containing bin\vigilia-daemon.exe
   and bin\saver\Vigilia.scr. When provided, no build tools are required.
.PARAMETER SkipBuild
   Skip building from source (requires binaries to already exist under daemon\target\release and
   the destination saver folder).
.PARAMETER ActivateScreenSaver
   Configures Windows Screen Saver (HKCU\Control Panel\Desktop\SCRNSAVE.EXE) to use Vigilia.scr.
.PARAMETER InstallRoot
   Target installation directory (defaults to %LOCALAPPDATA%\Vigilia).
#>
[CmdletBinding()]
param(
   [string]$PrebuiltDir = "",
   [switch]$SkipBuild,
   [switch]$ActivateScreenSaver,
   [string]$InstallRoot = (Join-Path $env:LOCALAPPDATA "Vigilia")
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$binDir = Join-Path $InstallRoot "bin"
$saverDir = Join-Path $binDir "saver"
$taskName = "VigiliaTelemetryDaemon"

Write-Host "=== Vigilia Windows Installer ===" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
New-Item -ItemType Directory -Force -Path $saverDir | Out-Null

# Stop any running instances so binary upgrades never hit Windows file locks
if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
   Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
}
Get-Process -Name "vigilia-daemon", "Vigilia*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 400

if (-not [string]::IsNullOrWhiteSpace($PrebuiltDir)) {
   $resolvedPrebuilt = (Resolve-Path $PrebuiltDir).Path
   $daemonSrc = Join-Path $resolvedPrebuilt "bin\vigilia-daemon.exe"
   $prebuiltSaverDir = Join-Path $resolvedPrebuilt "bin\saver"

   if (-not (Test-Path $daemonSrc)) { throw "Prebuilt daemon not found at $daemonSrc" }
   if (-not (Test-Path $prebuiltSaverDir)) { throw "Prebuilt saver folder not found at $prebuiltSaverDir" }

   Write-Host "[1/4] Installing prebuilt Vigilia binaries into $binDir..." -ForegroundColor Cyan
   Copy-Item $daemonSrc (Join-Path $binDir "vigilia-daemon.exe") -Force
   if (Test-Path $saverDir) { Remove-Item $saverDir -Recurse -Force }
   Copy-Item $prebuiltSaverDir $saverDir -Recurse -Force

   foreach ($helper in @("Uninstall-Vigilia.ps1", "Uninstall-Vigilia.cmd", "Launch-Vigilia.cmd", "INSTALL.md", "LICENSE")) {
      $src = Join-Path $resolvedPrebuilt $helper
      if (Test-Path $src) { Copy-Item $src (Join-Path $InstallRoot $helper) -Force }
   }
}
else {
   if (-not $SkipBuild) {
      Write-Host "[1/4] Building Rust vigilia-daemon (release)..." -ForegroundColor Cyan
      $env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"
      Push-Location (Join-Path $repoRoot "daemon")
      try {
         cargo build --release --locked
         if ($LASTEXITCODE -ne 0) { throw "cargo build failed with exit code $LASTEXITCODE" }
      }
      finally {
         Pop-Location
      }

      Write-Host "[2/4] Publishing self-contained Windows Vigilia screen saver (win-x64)..." -ForegroundColor Cyan
      Push-Location (Join-Path $repoRoot "windows")
      try {
         dotnet publish src/Vigilia.Windows/Vigilia.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:UseSharedCompilation=false -nr:false -warnaserror -o $saverDir
         if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed with exit code $LASTEXITCODE" }
      }
      finally {
         Pop-Location
      }
   }

   $daemonSrc = Join-Path $repoRoot "daemon\target\release\vigilia-daemon.exe"
   if (-not (Test-Path $daemonSrc)) { throw "Daemon binary not found at $daemonSrc" }
   Copy-Item $daemonSrc (Join-Path $binDir "vigilia-daemon.exe") -Force
}

$daemonDst = Join-Path $binDir "vigilia-daemon.exe"
$saverExe = Join-Path $saverDir "Vigilia.exe"
$saverScr = Join-Path $saverDir "Vigilia.scr"

if (-not (Test-Path $saverExe)) { throw "Published Vigilia.exe not found at $saverExe" }
Copy-Item $saverExe $saverScr -Force

Write-Host "[3/4] Validating shaders & registering unprivileged logon Scheduled Task..." -ForegroundColor Cyan
$validateProc = Start-Process -FilePath $saverExe -ArgumentList "--validate-shaders" -NoNewWindow -Wait -PassThru
if ($validateProc.ExitCode -ne 0) { throw "Shader validation failed on installed binary (exit $($validateProc.ExitCode))" }

$action = New-ScheduledTaskAction -Execute $daemonDst
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Days 0)
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Description "Vigilia read-only fleet & T3 Code telemetry daemon" -Force | Out-Null
Start-ScheduledTask -TaskName $taskName

# Verify daemon health endpoint
$healthy = $false
for ($attempt = 0; $attempt -lt 10; $attempt++) {
   Start-Sleep -Milliseconds 500
   try {
      $resp = Invoke-RestMethod -Uri "http://127.0.0.1:19773/healthz" -TimeoutSec 2
      if ($resp.status -eq "ok") {
         $healthy = $true
         break
      }
   }
   catch {
      # Retry while daemon warms up
   }
}

Write-Host "[4/4] Creating Start Menu shortcuts..." -ForegroundColor Cyan
$startMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Vigilia"
New-Item -ItemType Directory -Force -Path $startMenuDir | Out-Null
$wsh = New-Object -ComObject WScript.Shell

$liveShortcut = $wsh.CreateShortcut((Join-Path $startMenuDir "Vigilia Live View.lnk"))
$liveShortcut.TargetPath = $saverExe
$liveShortcut.Arguments = "--windowed"
$liveShortcut.WorkingDirectory = $saverDir
$liveShortcut.Description = "Launch Vigilia 3D Mainframe Metropolis in windowed mode"
$liveShortcut.Save()

$cfgShortcut = $wsh.CreateShortcut((Join-Path $startMenuDir "Vigilia Settings.lnk"))
$cfgShortcut.TargetPath = $saverScr
$cfgShortcut.Arguments = "/c"
$cfgShortcut.WorkingDirectory = $saverDir
$cfgShortcut.Description = "Configure Vigilia Screen Saver"
$cfgShortcut.Save()

if ($ActivateScreenSaver) {
   $desktopKey = "HKCU:\Control Panel\Desktop"
   Set-ItemProperty -Path $desktopKey -Name "SCRNSAVE.EXE" -Value $saverScr
   Set-ItemProperty -Path $desktopKey -Name "ScreenSaveActive" -Value "1"
   $existingTimeout = (Get-ItemProperty -Path $desktopKey -Name "ScreenSaveTimeOut" -ErrorAction SilentlyContinue).ScreenSaveTimeOut
   if (-not $existingTimeout -or [int]$existingTimeout -le 0) {
      Set-ItemProperty -Path $desktopKey -Name "ScreenSaveTimeOut" -Value "300"
   }
   Start-Process -FilePath "rundll32.exe" -ArgumentList "user32.dll,UpdatePerUserSystemParameters", "1,", "True" -NoNewWindow -Wait
   Write-Host "Activated Vigilia.scr as your Windows Screen Saver." -ForegroundColor Green
}

Write-Host ""
Write-Host "Vigilia installed cleanly!" -ForegroundColor Green
Write-Host "  Daemon:       $daemonDst (Scheduled Task '$taskName', healthy=$healthy)"
Write-Host "  Screen Saver: $saverScr"
Write-Host "  Settings:     & '$saverScr' /c"
Write-Host "  Windowed:     & '$saverExe' --windowed"
if (-not $ActivateScreenSaver) {
   Write-Host "  Tip: Re-run with -ActivateScreenSaver or right-click Vigilia.scr -> Install."
}
