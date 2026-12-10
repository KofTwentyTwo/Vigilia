@echo off
setlocal
set "ROOT=%~dp0"

set "DAEMON=%ROOT%daemon\target\release\vigilia-daemon.exe"
if not exist "%DAEMON%" set "DAEMON=%ROOT%daemon\target\debug\vigilia-daemon.exe"

set "SAVER=%ROOT%windows\src\Vigilia.Windows\bin\Release\net10.0-windows10.0.19041.0\Vigilia.exe"
if not exist "%SAVER%" set "SAVER=%ROOT%windows\src\Vigilia.Windows\bin\Debug\net10.0-windows10.0.19041.0\Vigilia.exe"

if not exist "%DAEMON%" (
   echo [Vigilia] Daemon binary not found. Build with: cd daemon ^&^& cargo build --release
   exit /b 1
)
if not exist "%SAVER%" (
   echo [Vigilia] Windows binary not found. Build with: cd windows ^&^& dotnet build Vigilia.slnx -c Release -p:Platform=x64
   exit /b 1
)

tasklist /FI "IMAGENAME eq vigilia-daemon.exe" 2>NUL | find /I "vigilia-daemon.exe" >NUL
if errorlevel 1 (
   start "" /B "%DAEMON%"
   timeout /t 2 /nobreak >NUL
)

start "" "%SAVER%" --windowed %*
