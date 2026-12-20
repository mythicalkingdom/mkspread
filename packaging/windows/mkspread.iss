; Inno Setup script for mkspread (Windows, 64 bit).  Built by tools/mkwininstall.sh (wine on Linux) or with
;   iscc /DSrc=<project folder> /DBin=<folder of mkspreadt.exe> /DVersion=<version> /DOutDirX=<output folder> packaging\windows\mkspread.iss
; mkspread is a console program: the start menu entry opens it in a console window.

#ifndef Version
  #define Version "0.0.0"
#endif
#ifndef Src
  #define Src ".."
#endif
#ifndef Bin
  #define Bin "..\build\win"
#endif
#ifndef OutDirX
  #define OutDirX "..\build"
#endif

[Setup]
; the id marks this program for upgrades and the uninstaller: never change it
AppId={{8C1A8F2E-4B67-4F5B-9D0A-2E6B3C9A7D15}
AppName=mkspread
AppVersion={#Version}
AppVerName=mkspread {#Version}
AppPublisher=mkspread
AppPublisherURL=https://github.com/mythicalkingdom/mkspread
AppSupportURL=https://github.com/mythicalkingdom/mkspread/issues
AppUpdatesURL=https://github.com/mythicalkingdom/mkspread/releases
DefaultDirName={autopf}\mkspread
DefaultGroupName=mkspread
DisableProgramGroupPage=yes
LicenseFile={#Src}\COPYING
OutputDir={#OutDirX}
OutputBaseFilename=mkspread-{#Version}-setup
UninstallDisplayIcon={app}\mkspreadt.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
ChangesEnvironment=yes
ChangesAssociations=yes
; a per user install by default (no administrator needed); the dialog lets the user choose all users
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "addtopath"; Description: "Add mkspread to the &PATH (so that it can be started from any console)"
Name: "assoc"; Description: "Open .&WK1 and .WKS worksheets with mkspread"; Flags: unchecked
Name: "desktopicon"; Description: "Create a &desktop shortcut"; Flags: unchecked

[Files]
Source: "{#Bin}\mkspreadt.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\COPYING"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Src}\docs\*.md"; DestDir: "{app}\docs"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\mkspread"; Filename: "{app}\mkspreadt.exe"; WorkingDir: "{userdocs}"
Name: "{autodesktop}\mkspread"; Filename: "{app}\mkspreadt.exe"; WorkingDir: "{userdocs}"; Tasks: desktopicon

[Registry]
Root: HKA; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Tasks: addtopath; Check: NeedsAddPath('{app}')
Root: HKA; Subkey: "Software\Classes\.wk1"; ValueType: string; ValueName: ""; ValueData: "mkspread.worksheet"; Flags: uninsdeletevalue; Tasks: assoc
Root: HKA; Subkey: "Software\Classes\.wks"; ValueType: string; ValueName: ""; ValueData: "mkspread.worksheet"; Flags: uninsdeletevalue; Tasks: assoc
Root: HKA; Subkey: "Software\Classes\mkspread.worksheet"; ValueType: string; ValueName: ""; ValueData: "Worksheet"; Flags: uninsdeletekey; Tasks: assoc
Root: HKA; Subkey: "Software\Classes\mkspread.worksheet\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\mkspreadt.exe"" ""%1"""; Tasks: assoc

[Run]
Filename: "{app}\mkspreadt.exe"; Parameters: "--demo"; Description: "Start mkspread with the sample worksheet"; Flags: nowait postinstall skipifsilent unchecked

[Code]
{ the folder is not in the PATH yet }
function NeedsAddPath(Param: string): Boolean;
var
  OrigPath: string;
begin
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'Environment', 'Path', OrigPath) then
    OrigPath := '';
  Result := Pos(';' + UpperCase(ExpandConstant(Param)) + ';', ';' + UpperCase(OrigPath) + ';') = 0;
end;
