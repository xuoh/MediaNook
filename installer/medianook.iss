; MediaNook Windows Installer Script (Inno Setup 6)
; Compiles cleanly via: iscc /DAppVersion=5.1.0 installer\medianook.iss

#ifndef AppVersion
  #define AppVersion "5.1.0"
#endif

#ifndef ReleaseDir
  #define ReleaseDir "..\build\windows\x64\runner\Release"
#endif

#ifndef OutputDir
  #define OutputDir "..\dist"
#endif

#define AppName "MediaNook"
#define AppPublisher "xuoh"
#define AppURL "https://github.com/xuoh/MediaNook"
#define AppExeName "MediaNook.exe"
#define AppId "{{E9D4F54A-8E5D-4F0F-9D9E-3C2A6A9B4140}"

[Setup]
AppId={#AppId}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
DefaultDirName={localappdata}\Programs\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
LicenseFile=..\LICENSE
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=MediaNook-{#AppVersion}-windows-x64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ChangesAssociations=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Default.isl,languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
english.AssocGroup=Windows Explorer Integration:
english.AssocBooks=Register Open With / file associations for Books (.epub, .mobi, .azw3, .pdf, .txt)
english.AssocComics=Register Open With / file associations for Comics (.cbz, .cbr, .cb7)
english.AssocMedia=Add MediaNook to Explorer 'Open With' for Video & Audio (.mp4, .mkv, .flac, .mp3)

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "assoc_books"; Description: "{cm:AssocBooks}"; GroupDescription: "{cm:AssocGroup}"
Name: "assoc_comics"; Description: "{cm:AssocComics}"; GroupDescription: "{cm:AssocGroup}"
Name: "assoc_media"; Description: "{cm:AssocMedia}"; GroupDescription: "{cm:AssocGroup}"

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Registry]
; Register MediaNook under HKCU Applications for "Open With"
Root: HKCU; Subkey: "Software\Classes\Applications\{#AppExeName}"; ValueType: string; ValueName: "FriendlyAppName"; ValueData: "{#AppName}"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Applications\{#AppExeName}\DefaultIcon"; ValueType: string; ValueData: """{app}\{#AppExeName}"",0"
Root: HKCU; Subkey: "Software\Classes\Applications\{#AppExeName}\shell\open\command"; ValueType: string; ValueData: """{app}\{#AppExeName}"" ""%1"""

; ProgID for direct file associations
Root: HKCU; Subkey: "Software\Classes\MediaNook.MediaFile"; ValueType: string; ValueData: "MediaNook Media File"; Flags: uninsdeletekey; Tasks: assoc_books assoc_comics assoc_media
Root: HKCU; Subkey: "Software\Classes\MediaNook.MediaFile\DefaultIcon"; ValueType: string; ValueData: """{app}\{#AppExeName}"",0"; Tasks: assoc_books assoc_comics assoc_media
Root: HKCU; Subkey: "Software\Classes\MediaNook.MediaFile\shell\open\command"; ValueType: string; ValueData: """{app}\{#AppExeName}"" ""%1"""; Tasks: assoc_books assoc_comics assoc_media

; Books (.epub, .mobi, .azw3, .pdf, .txt -> OpenWithProgids so we never hijack user defaults destructively)
Root: HKCU; Subkey: "Software\Classes\.epub\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_books
Root: HKCU; Subkey: "Software\Classes\.mobi\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_books
Root: HKCU; Subkey: "Software\Classes\.azw3\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_books
Root: HKCU; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_books
Root: HKCU; Subkey: "Software\Classes\.txt\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_books

; Comics (.cbz, .cbr, .cb7)
Root: HKCU; Subkey: "Software\Classes\.cbz\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_comics
Root: HKCU; Subkey: "Software\Classes\.cbr\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_comics
Root: HKCU; Subkey: "Software\Classes\.cb7\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_comics

; Video & Audio Open With entries
Root: HKCU; Subkey: "Software\Classes\.mp4\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_media
Root: HKCU; Subkey: "Software\Classes\.mkv\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_media
Root: HKCU; Subkey: "Software\Classes\.flac\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_media
Root: HKCU; Subkey: "Software\Classes\.mp3\OpenWithProgids"; ValueType: string; ValueName: "MediaNook.MediaFile"; ValueData: ""; Flags: uninsdeletevalue; Tasks: assoc_media

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
