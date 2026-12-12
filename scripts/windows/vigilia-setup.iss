; Vigilia Native Windows Setup Wizard (Inno Setup 6)
; Per-user unprivileged installation (zero UAC admin prompt required)

#ifndef MyAppVersion
   #define MyAppVersion "0.5.0"
#endif
#ifndef StageDir
   #define StageDir "..\..\dist\vigilia-0.5.0-win-x64"
#endif
#ifndef OutputDir
   #define OutputDir "..\..\dist"
#endif

[Setup]
AppId={{8D6E4A2F-5C91-4B7A-9F3B-2C1E74A9D6B0}
AppName=Vigilia
AppVersion={#MyAppVersion}
AppVerName=Vigilia {#MyAppVersion}
AppPublisher=KofTwentyTwo
AppPublisherURL=https://github.com/KofTwentyTwo/Vigilia
AppSupportURL=https://github.com/KofTwentyTwo/Vigilia
AppUpdatesURL=https://github.com/KofTwentyTwo/Vigilia/releases
DefaultDirName={localappdata}\Vigilia
DefaultGroupName=Vigilia
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
SetupIconFile=..\..\assets\icons\vigilia.ico
UninstallDisplayIcon={app}\bin\saver\Vigilia.exe
UninstallDisplayName=Vigilia
WizardStyle=modern
WizardImageFile=..\..\assets\icons\vigilia-wizard-sidebar.bmp
WizardSmallImageFile=..\..\assets\icons\vigilia-wizard-small.bmp
Compression=lzma2/max
SolidCompression=yes
OutputDir={#OutputDir}
OutputBaseFilename=Vigilia-{#MyAppVersion}-Windows-Setup
CloseApplications=force
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "activatescreensaver"; Description: "Set Vigilia as my active Windows screen saver"; GroupDescription: "Screen Saver Options:"
Name: "startatlogon"; Description: "Start the local Vigilia telemetry service automatically at sign-in"; GroupDescription: "Background Service:"
Name: "desktopicon"; Description: "Create a desktop shortcut for Vigilia (Live Fleet Monitor)"; GroupDescription: "Additional Shortcuts:"; Flags: unchecked

[Files]
Source: "{#StageDir}\bin\vigilia-daemon.exe"; DestDir: "{app}\bin"; Flags: ignoreversion
Source: "{#StageDir}\bin\saver\*"; DestDir: "{app}\bin\saver"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Vigilia"; Filename: "{app}\bin\saver\Vigilia.exe"; Parameters: "--windowed"; IconFilename: "{app}\bin\saver\Vigilia.exe"; Comment: "Launch Vigilia Live Fleet Monitor"
Name: "{group}\Vigilia Settings"; Filename: "{app}\bin\saver\Vigilia.scr"; Parameters: "/c"; IconFilename: "{app}\bin\saver\Vigilia.exe"; Comment: "Configure Vigilia theme, HUD, and telemetry"
Name: "{group}\Uninstall Vigilia"; Filename: "{uninstallexe}"
Name: "{userdesktop}\Vigilia"; Filename: "{app}\bin\saver\Vigilia.exe"; Parameters: "--windowed"; IconFilename: "{app}\bin\saver\Vigilia.exe"; Tasks: desktopicon; Comment: "Launch Vigilia Live Fleet Monitor"

[Registry]
Root: HKCU; Subkey: "Control Panel\Desktop"; ValueType: string; ValueName: "SCRNSAVE.EXE"; ValueData: "{app}\bin\saver\Vigilia.scr"; Tasks: activatescreensaver
Root: HKCU; Subkey: "Control Panel\Desktop"; ValueType: string; ValueName: "ScreenSaveActive"; ValueData: "1"; Tasks: activatescreensaver

[Run]
Filename: "schtasks.exe"; Parameters: "/Create /F /SC ONLOGON /TN ""VigiliaTelemetryDaemon"" /TR ""\""{app}\bin\vigilia-daemon.exe\"""" /RL LIMITED"; Flags: runhidden waituntilterminated; Tasks: startatlogon
Filename: "schtasks.exe"; Parameters: "/Run /TN ""VigiliaTelemetryDaemon"""; Flags: runhidden waituntilterminated; Tasks: startatlogon; StatusMsg: "Starting local Vigilia telemetry service..."
Filename: "{app}\bin\saver\Vigilia.exe"; Parameters: "--windowed"; Description: "Launch Vigilia Live Fleet Monitor now"; Flags: nowait postinstall skipifsilent unchecked

[UninstallRun]
Filename: "taskkill.exe"; Parameters: "/F /IM vigilia-daemon.exe"; Flags: runhidden waituntilterminated; RunOnceId: "StopVigiliaDaemon"
Filename: "taskkill.exe"; Parameters: "/F /IM Vigilia.scr"; Flags: runhidden waituntilterminated; RunOnceId: "StopVigiliaScr"
Filename: "taskkill.exe"; Parameters: "/F /IM Vigilia.exe"; Flags: runhidden waituntilterminated; RunOnceId: "StopVigiliaExe"
Filename: "schtasks.exe"; Parameters: "/Delete /F /TN ""VigiliaTelemetryDaemon"""; Flags: runhidden waituntilterminated; RunOnceId: "DeleteVigiliaTask"

[Code]
const
  SPI_SETSCREENSAVEACTIVE = $0011;
  SPIF_UPDATEINIFILE = $01;
  SPIF_SENDCHANGE = $02;

function SystemParametersInfo(uiAction, uiParam: Cardinal; pvParam: Cardinal; fWinIni: Cardinal): Boolean;
  external 'SystemParametersInfoW@user32.dll stdcall';

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Exec('taskkill.exe', '/F /IM vigilia-daemon.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM Vigilia.scr', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Exec('taskkill.exe', '/F /IM Vigilia.exe', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Sleep(250);
  Result := '';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  TimeoutVal: String;
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('activatescreensaver') then
  begin
    if not RegQueryStringValue(HKCU, 'Control Panel\Desktop', 'ScreenSaveTimeOut', TimeoutVal) or (Trim(TimeoutVal) = '') then
    begin
      RegWriteStringValue(HKCU, 'Control Panel\Desktop', 'ScreenSaveTimeOut', '600');
    end;
    SystemParametersInfo(SPI_SETSCREENSAVEACTIVE, 1, 0, SPIF_UPDATEINIFILE or SPIF_SENDCHANGE);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  CurrentSaver: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    if RegQueryStringValue(HKCU, 'Control Panel\Desktop', 'SCRNSAVE.EXE', CurrentSaver) then
    begin
      if Pos('vigilia', LowerCase(CurrentSaver)) > 0 then
      begin
        RegDeleteValue(HKCU, 'Control Panel\Desktop', 'SCRNSAVE.EXE');
      end;
    end;
  end;
end;
