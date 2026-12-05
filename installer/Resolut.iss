; Instalador do Resolut (Inno Setup 6).
; Gerar:  powershell -ExecutionPolicy Bypass -File installer\build.ps1
; Saída:  dist\Resolut-Setup-<versão>.exe

#define AppName    "Resolut"
#ifndef AppVersion
  #define AppVersion "0.0.0"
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
; Arquivos de Programas: só administrador altera. Importante porque a tarefa agendada roda
; o app como administrador; numa pasta do usuário, qualquer programa poderia trocar o script.
; O app guarda settings.json e o log nessa mesma pasta.
DefaultDirName={autopf}\{#AppName}
; O AppId é o mesmo da época em que o app se chamava StretchToggle: assim a entrada antiga
; em "Aplicativos instalados" é substituída. Não reaproveita a pasta antiga (Instalar.ps1 a migra).
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
; Administrador: necessário para criar a tarefa que inicia o app elevado no login.
PrivilegesRequired=admin
OutputDir=..\dist
OutputBaseFilename={#AppName}-Setup-{#AppVersion}
SetupIconFile=Resolut.ico
UninstallDisplayIcon={app}\Resolut.ico
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

[Languages]
Name: "ptbr"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
Source: "..\src\Resolut.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\src\Instalar.ps1";      DestDir: "{app}"; Flags: ignoreversion
Source: "..\src\Desinstalar.ps1";   DestDir: "{app}"; Flags: ignoreversion
Source: "Resolut.ico";        DestDir: "{app}"; Flags: ignoreversion

[InstallDelete]
; Atalho do nome antigo.
Type: files; Name: "{autoprograms}\StretchToggle.lnk"

[Icons]
; Atalho no Menu Iniciar para abrir o app de novo depois de usar "Sair".
Name: "{autoprograms}\{#AppName}"; Filename: "{sys}\schtasks.exe"; Parameters: "/run /tn {#AppName}"; \
    IconFilename: "{app}\Resolut.ico"; Comment: "Abre o Resolut na bandeja"; Flags: runminimized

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
