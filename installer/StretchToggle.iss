; Instalador do StretchToggle (Inno Setup 6).
; Gerar:  powershell -ExecutionPolicy Bypass -File installer\build.ps1
; Saída:  dist\StretchToggle-Setup-<versão>.exe

#define AppName    "StretchToggle"
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif
#define AppURL     "https://github.com/jeandata/Resolut"

[Setup]
AppId={{6C1E7F0B-4C1D-4E7A-9B57-5A3E2F1D8C40}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=jeandata
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}/issues
AppUpdatesURL={#AppURL}/releases
; Mesma pasta usada pelos scripts: o app grava settings.json e o log ao lado dele.
DefaultDirName={localappdata}\{#AppName}
DisableDirPage=yes
DisableProgramGroupPage=yes
UsedUserAreasWarning=no
; Administrador: necessário para criar a tarefa que inicia o app elevado no login.
PrivilegesRequired=admin
OutputDir=..\dist
OutputBaseFilename={#AppName}-Setup-{#AppVersion}
SetupIconFile=StretchToggle.ico
UninstallDisplayIcon={app}\StretchToggle.ico
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

[Languages]
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
Source: "..\src\StretchToggle.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\src\Instalar.ps1";      DestDir: "{app}"; Flags: ignoreversion
Source: "..\src\Desinstalar.ps1";   DestDir: "{app}"; Flags: ignoreversion
Source: "StretchToggle.ico";        DestDir: "{app}"; Flags: ignoreversion

[Icons]
; Atalho no Menu Iniciar para abrir o app de novo depois de usar "Sair".
Name: "{autoprograms}\{#AppName}"; Filename: "{sys}\schtasks.exe"; Parameters: "/run /tn {#AppName}"; \
    IconFilename: "{app}\StretchToggle.ico"; Comment: "Abre o StretchToggle na bandeja"; Flags: runminimized

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; \
    Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\Instalar.ps1"" -Silent"; \
    StatusMsg: "Registrando a inicialização com o Windows..."; Flags: runhidden waituntilterminated

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; \
    Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\Desinstalar.ps1"" -Silent -KeepFiles"; \
    RunOnceId: "RemoverTarefa"; Flags: runhidden waituntilterminated

[UninstallDelete]
; Remove também settings.json, o log e o estado dos monitores.
Type: filesandordirs; Name: "{app}"
