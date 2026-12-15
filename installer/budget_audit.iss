#define AppExe "budget_audit.exe"   ; confirm with the grep above

[Setup]
AppName=Budget Audit
AppVersion={#AppVersion}
AppPublisher=Victor
DefaultDirName={autopf}\Budget Audit
DefaultGroupName=Budget Audit
OutputBaseFilename=BudgetAudit-{#AppVersion}-windows-setup
Compression=lzma2
SolidCompression=yes
UninstallDisplayName=Budget Audit

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"

[Icons]
Name: "{group}\Budget Audit"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\Budget Audit"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Launch Budget Audit"; Flags: nowait postinstall skipifsilent