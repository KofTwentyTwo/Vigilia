<#
.SYNOPSIS
   Stops and removes the Vigilia logon Scheduled Task, shortcuts, screen saver registration,
   and local binaries for the current user.
.PARAMETER InstallRoot
   Target installation directory (defaults to %LOCALAPPDATA%\Vigilia).
.PARAMETER PurgeConfig
   Also delete %APPDATA%\Vigilia (vigilia.toml and saved screen saver settings).
#>
[CmdletBinding()]
param(
   [string]$InstallRoot = (Join-Path $env:LOCALAPPDATA "Vigilia"),
   [switch]$PurgeConfig
)

$ErrorActionPreference = "Stop"
$taskName = "VigiliaTelemetryDaemon"

if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
   Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
   Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
   Write-Host "Removed Scheduled Task '$taskName'." -ForegroundColor Yellow
}

Get-Process -Name "vigilia-daemon", "Vigilia*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300

$desktopKey = "HKCU:\Control Panel\Desktop"
$currentSaver = (Get-ItemProperty -Path $desktopKey -Name "SCRNSAVE.EXE" -ErrorAction SilentlyContinue)."SCRNSAVE.EXE"
if ($currentSaver -and ($currentSaver -like "*Vigilia.scr*")) {
   Remove-ItemProperty -Path $desktopKey -Name "SCRNSAVE.EXE" -ErrorAction SilentlyContinue
   Write-Host "Cleared Windows Screen Saver registration ($currentSaver)." -ForegroundColor Yellow
}

$startMenuDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Vigilia"
if (Test-Path $startMenuDir) {
   Remove-Item $startMenuDir -Recurse -Force
   Write-Host "Removed Start Menu shortcuts." -ForegroundColor Yellow
}

$binDir = Join-Path $InstallRoot "bin"
if (Test-Path $binDir) {
   Remove-Item $binDir -Recurse -Force
   Write-Host "Removed $binDir." -ForegroundColor Yellow
}

if ($PurgeConfig) {
   $cfgDir = Join-Path $env:APPDATA "Vigilia"
   if (Test-Path $cfgDir) {
      Remove-Item $cfgDir -Recurse -Force
      Write-Host "Purged config at $cfgDir." -ForegroundColor Yellow
   }
}

Write-Host "Vigilia uninstalled cleanly." -ForegroundColor Green
