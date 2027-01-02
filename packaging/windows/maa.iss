; Inno Setup script for MaaAssistantArknights.
;
; Values come from the environment (set by packaging/windows/build.ps1):
;   MAA_VERSION   version without the leading "v" (e.g. 6.24.0)
;   MAA_ARCH      amd64 | arm64
;   MAA_SRC_DIR   extracted upstream win-<arch>.zip
;   MAA_OUT_DIR   directory to write the installer into
;   MAA_LICENSE   optional license text shown on the license page
; Switches are passed as /DFastCompress and /DAllUsers.
;
; The installer is per-user by default (PrivilegesRequired=lowest), which needs
; no administrator rights and installs under %LOCALAPPDATA%\Programs. The user
; can still choose a machine-wide install in the privileges dialog.

#define AppName "MaaAssistantArknights"
#define AppExe "MAA.exe"
#define AppPublisher "MaaAssistantArknights"
#define AppUrl "https://github.com/MaaAssistantArknights/MaaAssistantArknights"

#ifndef AppVersion
  #define AppVersion GetEnv("MAA_VERSION")
#endif
#ifndef AppArch
  #define AppArch GetEnv("MAA_ARCH")
#endif
#ifndef SourceDir
  #define SourceDir GetEnv("MAA_SRC_DIR")
#endif
#ifndef OutputDir
  #define OutputDir GetEnv("MAA_OUT_DIR")
#endif
#ifndef LicensePath
  #define LicensePath GetEnv("MAA_LICENSE")
#endif

#if AppVersion == ""
  #error MAA_VERSION is not set
#endif
#if SourceDir == ""
  #error MAA_SRC_DIR is not set
#endif
#if OutputDir == ""
  #error MAA_OUT_DIR is not set
#endif

; Inno Setup has no "arm64compatible" identifier: Arm64 builds use "arm64",
; x64 builds use "x64compatible" (which also matches Arm64 Windows 11).
#if AppArch == "arm64"
  #define ArchAllowed "arm64"
#else
  #define ArchAllowed "x64compatible"
#endif

#ifdef FastCompress
  #define CompressionKind "lzma2/fast"
#else
  #define CompressionKind "lzma2/max"
#endif

#ifdef AllUsers
  #define AppPrivileges "admin"
#else
  #define AppPrivileges "lowest"
#endif

[Setup]
AppId={{8D0F2A64-3C4E-4B2A-9C1D-5E7A9F1B6C42}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppUrl}
AppSupportURL={#AppUrl}
AppUpdatesURL={#AppUrl}
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\MAA
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
UninstallDisplayName={#AppName}
UninstallDisplayIcon={app}\{#AppExe}
OutputDir={#OutputDir}
OutputBaseFilename=MAA-{#AppVersion}-windows-{#AppArch}-setup
Compression={#CompressionKind}
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired={#AppPrivileges}
#ifndef AllUsers
PrivilegesRequiredOverridesAllowed=dialog commandline
#endif
ArchitecturesAllowed={#ArchAllowed}
ArchitecturesInstallIn64BitMode={#ArchAllowed}
CloseApplications=yes
RestartApplications=no
#if LicensePath != ""
LicenseFile={#LicensePath}
#endif

[Languages]
; The five languages MaaAssistantArknights itself ships: Simplified Chinese,
; Traditional Chinese, English, Japanese and Korean. The two Chinese
; translations are listed under https://jrsoftware.org/files/istrans/ but are
; not bundled with the Inno Setup installer, so they ship next to this script;
; Japanese and Korean come from the compiler's own Languages directory.
Name: "chinesesimp"; MessagesFile: "ChineseSimplified.isl"
Name: "chinesetrad"; MessagesFile: "ChineseTraditional.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autoprograms}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
