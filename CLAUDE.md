# Resolut: memória do projeto

App de bandeja para Windows que alterna, com um clique, entre a **resolução oficial** (nativa do monitor) e uma **resolução estendida** (personalizada/esticada, ex.: 1280x882 para Valorant). Ao aplicar a estendida, desativa os monitores no Gerenciador de Dispositivos; ao voltar, reativa.

- Repositório público: https://github.com/jeandata/Resolut (branch `main`)
- Idioma: **português do Brasil** em tudo (código comentado, textos da interface, README, commits).
- Termos da interface: "Resolução oficial" e "Resolução estendida". A estendida "principal" é a que o clique esquerdo aplica.

## Estrutura

| Caminho | O que é |
|---|---|
| `src/Resolut.ps1` | O app inteiro (PowerShell 5.1 + WinForms + C# via `Add-Type`). |
| `src/Instalar.ps1` | Copia para `C:\Program Files\Resolut`, migra instalações antigas, registra a tarefa agendada `Resolut` e inicia. `-Silent` quando chamado pelo instalador. |
| `src/Desinstalar.ps1` | Para o app, reativa monitores, remove a tarefa. `-Silent -KeepFiles` quando chamado pelo desinstalador. |
| `installer/Resolut.iss` | Script do Inno Setup 6 (gera o `.exe`). |
| `installer/build.ps1` | Compila o instalador. Lê a versão de `$AppVersion` em `src/Resolut.ps1`. |
| `installer/make-icon.ps1` | Gera `installer/Resolut.ico` (multi-tamanho, PNG). |
| `assets/` | `icon.png` (256 px, para o README) e `download-windows.svg` (botão do README). |
| `dist/` | Saída do build (fora do git). |

## Como o app funciona (`src/Resolut.ps1`)

Seções do arquivo, em ordem: configurações salvas → detecção → monitores → ações → bandeja → aviso na tela (OSD) → menu → atualização automática → inicialização.

- **Instância única:** mutex `Global\ResolutTray`.
- **Detecção** (`Update-Detection`):
  - Oficial = resolução preferida do EDID (WMI `root\wmi` `WmiMonitorListedSupportedSourceModes`), com a maior taxa disponível.
  - Estendidas = modos do Windows que não estão no EDID. Com NVIDIA, filtra pelos pares largura/altura do valor binário `CustomDisplay` em `HKLM:\SYSTEM\CurrentControlSet\Control\Video\{GUID}\000X` (o adaptador NVIDIA tem `NV_Modes`). Sem NVIDIA, exclui `$NonCustomModes`.
  - Com monitores desativados não há EDID: a detecção é pulada e usa o que está salvo em `settings.json`.
- **Dados** ficam na própria pasta do app (`C:\Program Files\Resolut`): `settings.json` (Principal, Native, Customs), `disabled-monitors.txt`, `last-update-check.txt`, `Resolut.log`.
- **Ações:** `Enter-Custom` e `Exit-Custom` passam por `Invoke-Guarded` (evita cliques sobrepostos, debounce de 1,5 s) e mostram o OSD antes e depois da troca.
- **Bandeja:** ícone desenhado em código (`New-TrayIcon`): monitor em linhas, branco na barra escura e escuro na clara; setas vermelhas quando está na estendida. `Set-TrayPinned` marca `IsPromoted=1` em `HKCU:\Control Panel\NotifyIconSettings` para o ícone não ficar na área oculta.
- **OSD:** classe C# `OsdForm` (não rouba foco: `WS_EX_NOACTIVATE`, cantos arredondados via DWM). Usar `Show-Osd` para qualquer aviso ao usuário; não usar balões.
- **Menu do clique direito** (montado a cada abertura em `Build-Menu`): `⬆ Atualizar para a versão X` (se houver) · **Resolução oficial** · **Resolução estendida** (✓ = em uso, "(principal)" = a do clique esquerdo) · Buscar atualizações · Recarregar resoluções · Abrir log · Sair.

## Atualização automática

- `Find-Update` consulta `https://api.github.com/repos/jeandata/Resolut/releases/latest`, no máximo uma vez a cada 24 h (data salva em `last-update-check.txt`, gravada só quando a consulta dá certo) ou pelo menu "Buscar atualizações". Uma resposta 404 significa que ainda não há Release e conta como "já está na mais recente".
- Compara a tag (`v1.2.0`) com `$AppVersion` e procura o asset `Resolut-Setup-*.exe`.
- `Install-Update` baixa para `C:\Program Files\Resolut\updates`, confere o SHA-256 (`digest` do asset no GitHub) e roda `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-`. O `Instalar.ps1` (via `[Run]` do Inno) encerra a instância atual e inicia a nova.

## Publicar uma versão nova

1. Aumentar `$AppVersion` no topo de `src/Resolut.ps1`. É a única fonte da versão.
2. `powershell -ExecutionPolicy Bypass -File .\installer\build.ps1` gera `dist\Resolut-Setup-<versão>.exe` e a cópia `dist\Resolut-Setup.exe`.
3. Commit + push.
4. `gh release create v<versão> dist\Resolut-Setup-<versão>.exe dist\Resolut-Setup.exe --title "Resolut <versão>" --notes "..."`
   - Os **dois** arquivos são obrigatórios: o versionado é o que a atualização automática procura; o de nome fixo é o que o botão "Download for Windows" do README baixa (`releases/latest/download/Resolut-Setup.exe`).
   - O modo automático do Claude Code bloqueia `gh release create`. Ou o usuário roda, ou libera a permissão.

Ferramenta de build: Inno Setup 6 (`winget install JRSoftware.InnoSetup`, instalado por usuário em `%LOCALAPPDATA%\Programs\Inno Setup 6`).

## Regras de segurança (não regredir)

- A tarefa agendada roda o app **como administrador sem UAC** (`RunLevel Highest`, no logon). Por isso tudo o que o app executa ou lê precisa ficar numa pasta que só administrador altera: `C:\Program Files\Resolut`. **Nunca** voltar a instalar ou baixar para `%LOCALAPPDATA%` ou `%TEMP%`.
- Do arquivo de estado, só reativar dispositivos cuja classe seja `Monitor`.
- Atualização: sempre conferir o SHA-256 antes de executar; baixar só da Release do próprio repositório.
- Nada de segredos, caminhos pessoais ou dados do usuário no repositório (ele é público).

## Instalador (`installer/Resolut.iss`)

- `AppId={6C1E7F0B-4C1D-4E7A-9B57-5A3E2F1D8C40}`. Não mudar: é o mesmo da época do nome antigo e é o que faz atualizações substituírem a instalação em vez de duplicar.
- `DefaultDirName={autopf}\Resolut`, `UsePreviousAppDir=no`, `PrivilegesRequired=admin`, idioma `BrazilianPortuguese`.
- `[InstallDelete]` remove o atalho antigo `StretchToggle.lnk`. `Instalar.ps1` migra `settings.json` etc. de `%LOCALAPPDATA%\StretchToggle` e `%LOCALAPPDATA%\Resolut` e apaga essas pastas.

## Convenções e armadilhas

- **Encoding:** arquivos `.ps1` em **UTF-8 com BOM** (o PowerShell 5.1 lê sem BOM como ANSI e quebra os acentos). `README.md` e `CLAUDE.md` em UTF-8 **sem** BOM.
- **Nunca** editar arquivos com `Get-Content`/`Set-Content` do PowerShell 5.1 sem `-Encoding UTF8` na leitura: isso já corrompeu os acentos do README uma vez. Prefira o Edit/Write ou Python.
- Fim de linha: `.gitattributes` força CRLF em `.ps1` e LF em `.md`.
- PowerShell: comparar com `$null -ne $x` (com `$x -ne $null`, quando `$x` é coleção, o operador filtra em vez de testar). Para devolver uma coleção intacta de uma função, use `return ,$col`.
- `Add-Type` de classe sem membros públicos gera um aviso: use `-WarningAction SilentlyContinue`.
- O `System.Drawing` do .NET Framework não abre `.ico` com imagens PNG (`ToBitmap` falha). Para inspecionar, extraia os PNG do arquivo.
- O `$tray.Text` tem limite de 63 caracteres.
- NVIDIA: não dá para criar resolução personalizada com fatores de DSR ligados.

## Como testar sem mexer na tela

Copie `src/Resolut.ps1` para um arquivo de teste e troque o nome do mutex (o app instalado já segura `Global\ResolutTray`). Depois corte tudo a partir de `$Settings = Read-Settings` e coloque o código de teste: `Update-Detection`, `Build-Menu` e listagem de `$menu.Items`, `$osd.DrawToBitmap(...)` / `$menu.DrawToBitmap(...)` para gerar imagens, ou `Find-Update` com `Show-Osd` substituído por um stub. Rode com `powershell -STA`. Para a troca real de resolução é preciso o app instalado (administrador).

Para aplicar uma mudança no app instalado sem gerar instalador: `Stop-ScheduledTask Resolut`, copiar `src/Resolut.ps1` para `C:\Program Files\Resolut\` (precisa de administrador) e `Start-ScheduledTask Resolut`.

## Pendências e ideias

- Publicar a Release v1.1.0 (ainda não publicada; botão e badges do README dependem dela).
- Badge de licença: o projeto ainda não tem licença; decisão do dono.
- Badge/botão "Buy me a coffee": só se o dono fornecer o link.
- `.exe` sem assinatura digital: o SmartScreen avisa na primeira execução.
