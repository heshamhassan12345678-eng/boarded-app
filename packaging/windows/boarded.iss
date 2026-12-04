; Inno Setup script for the Windows installer of Boarded.
; Built by CI: ISCC /DAppVersion=0.1.0 /DArch=x64|arm64 /DSourceDir=<Release folder> /DOutputDir=<dir> boarded.iss
; Installs per user by default (no admin prompt); the user can choose "all users" in the first page.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef OutputDir
  #define OutputDir "Output"
#endif
#ifndef Arch
  #define Arch "x64"
#endif
#if Arch == "arm64"
  #define ArchAllowed "arm64"
#else
  #define ArchAllowed "x64compatible"
#endif

[Setup]
; Never change AppId: it is how new versions find and upgrade an existing install.
AppId={{808A5AB6-0E33-4741-BC23-3C3F98A96413}
AppName=Boarded
AppVersion={#AppVersion}
AppVerName=Boarded {#AppVersion}
AppPublisher=Boarded
AppPublisherURL=https://github.com/heshamhassan12345678-eng/boarded-app
AppSupportURL=https://github.com/heshamhassan12345678-eng/boarded-app/issues
DefaultDirName={autopf}\Boarded
DefaultGroupName=Boarded
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed={#ArchAllowed}
ArchitecturesInstallIn64BitMode={#ArchAllowed}
OutputDir={#OutputDir}
OutputBaseFilename=Boarded-{#AppVersion}-windows-{#Arch}-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\boarded.exe
UninstallDisplayName=Boarded
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Shortcuts from 0.1.0, when the app was called "Boarded App".
Type: files; Name: "{autoprograms}\Boarded App.lnk"
Type: files; Name: "{autodesktop}\Boarded App.lnk"

[Icons]
Name: "{autoprograms}\Boarded"; Filename: "{app}\boarded.exe"
Name: "{autodesktop}\Boarded"; Filename: "{app}\boarded.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\boarded.exe"; Description: "{cm:LaunchProgram,Boarded}"; Flags: nowait postinstall skipifsilent
