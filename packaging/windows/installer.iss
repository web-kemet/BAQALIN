; BAQALIN - Inno Setup 6 script
;
; Builds dist\BAQALIN-Setup.exe. Normally run by scripts\build-windows-bundle.ps1, which passes:
;   /DAppVersion=...   /DStageDir=...   /DAppDir=...
; Installs per user to %LOCALAPPDATA%\BAQALIN (no administrator rights needed).

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#ifndef StageDir
  #define StageDir "..\..\build\windows\stage"
#endif
#ifndef AppDir
  #define AppDir "..\..\dist\app"
#endif

#define MyAppName "BAQALIN"
#define PkgDir ExtractFileDir(SourcePath)

[Setup]
AppId={{6B1E2A7C-3F4D-4B8E-9A21-BA0A1C0DE715}
AppName={#MyAppName}
AppVersion={#AppVersion}
AppVerName={#MyAppName} {#AppVersion}
AppPublisher=Webkemet
AppPublisherURL=https://github.com/web-kemet/BAQALIN
DefaultDirName={localappdata}\BAQALIN
DefaultGroupName=BAQALIN
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=BAQALIN-Setup
SetupIconFile=..\..\build\windows\app.ico
UninstallDisplayIcon={app}\BAQALIN.exe
UninstallDisplayName=BAQALIN
Compression=lzma2/normal
SolidCompression=no
WizardStyle=modern
CloseApplications=yes
CloseApplicationsFilter=BAQALIN.exe
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"; Flags: checkedonce

[Dirs]
Name: "{app}\data"
Name: "{app}\data\mariadb"

[Files]
; Launcher and helpers
Source: "{#StageDir}\BAQALIN.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PkgDir}\router.php"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PkgDir}\init-db.ps1"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "{#PkgDir}\stop-processes.ps1"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "{#StageDir}\config\my.ini.template"; DestDir: "{app}\config"; Flags: ignoreversion

; PHP 8.2+ runtime (includes php.ini from packaging\windows)
Source: "{#StageDir}\runtime\php\*"; DestDir: "{app}\runtime\php"; Flags: ignoreversion recursesubdirs createallsubdirs

; MariaDB 10.6+ runtime
Source: "{#StageDir}\runtime\mariadb\*"; DestDir: "{app}\runtime\mariadb"; Flags: ignoreversion recursesubdirs createallsubdirs

; Production application (dist\app) -> {app}\app, so the web root is {app}\app\public
Source: "{#AppDir}\*"; DestDir: "{app}\app"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\BAQALIN"; Filename: "{app}\BAQALIN.exe"; WorkingDir: "{app}"; IconFilename: "{app}\BAQALIN.exe"
Name: "{group}\Uninstall BAQALIN"; Filename: "{uninstallexe}"
Name: "{userdesktop}\BAQALIN"; Filename: "{app}\BAQALIN.exe"; WorkingDir: "{app}"; IconFilename: "{app}\BAQALIN.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\BAQALIN.exe"; Description: "Start BAQALIN now"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Stop only processes that run from this install folder, before the files are removed.
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\tools\stop-processes.ps1"" -AppRoot ""{app}"""; Flags: runhidden waituntilterminated; RunOnceId: "StopBaqalinProcesses"

[Code]
// First-time database setup. It runs after the files are copied and while the wizard shows "Finishing".
// The setup is idempotent, so running it again after a failure is safe.
procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  Params: String;
begin
  if CurStep = ssPostInstall then
  begin
    Params := '-NoProfile -ExecutionPolicy Bypass -File "' + ExpandConstant('{app}\tools\init-db.ps1') +
              '" -AppRoot "' + ExpandConstant('{app}') + '"';
    if (not Exec('powershell.exe', Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode)) or (ResultCode <> 0) then
    begin
      MsgBox('The database setup did not finish (code ' + IntToStr(ResultCode) + ').' + #13#10 +
             'See ' + ExpandConstant('{app}\data\setup.log') + '. Then run BAQALIN again to retry the setup.',
             mbError, MB_OK);
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    // The data folder is kept on purpose, so sales and customer data survive an uninstall or reinstall.
    MsgBox('BAQALIN has been removed. Your data was kept in:' + #13#10 +
           ExpandConstant('{app}\data') + #13#10 +
           'Delete that folder yourself if you no longer need it.', mbInformation, MB_OK);
  end;
end;
