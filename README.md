# StretchToggle

App de bandeja para Windows que alterna, com um clique, entre as suas **resoluções personalizadas** (ex.: resolução esticada para Valorant) e a **resolução padrão** do PC.

- **Detecta sozinho** as resoluções personalizadas da máquina e a resolução padrão do monitor. Nada fica fixo no código.
- **Clique esquerdo:** aplica a resolução personalizada **principal** (a última usada). Se já estiver numa personalizada, volta para a padrão.
- **Clique direito:** mostra a resolução atual, a lista de personalizadas (a principal fica marcada) e a resolução padrão. Escolher outra personalizada aplica e a torna a principal.
- Ao aplicar uma personalizada, desativa os monitores no Gerenciador de Dispositivos. Ao voltar ao padrão, reativa os mesmos monitores.
- Inicia junto com o Windows (tarefa agendada com privilégio de administrador, sem aviso do UAC a cada login).
- O ícone é um monitor em linhas (branco na barra escura, escuro na clara). Numa resolução personalizada, aparecem setas vermelhas dentro dele.

## Como a detecção funciona

- **Resolução padrão:** a resolução preferida que o monitor informa (EDID), com a maior taxa de atualização que o Windows oferece nela.
- **Resoluções personalizadas:** modos que o Windows oferece e que o monitor não declara no EDID.
  - Com placa **NVIDIA**, só entram as que estão na lista de resoluções personalizadas do driver (registro `CustomDisplay`).
  - Com outras placas, são descartados os modos comuns que os drivers adicionam sozinhos (TV, underscan etc.).
- Com os monitores desativados o Windows não informa o EDID, então o app usa a última detecção salva em `settings.json`.
- Criou ou apagou uma resolução? Clique direito → **Atualizar lista**.

## Requisitos

- Windows 10/11 com PowerShell 5.1 (já vem no Windows).
- A resolução esticada precisa existir como resolução personalizada no driver de vídeo (ex.: **Painel de Controle da NVIDIA → Mudar resolução → Personalizar**). Para isso, os fatores de **DSR** precisam estar desligados.
- Para a imagem realmente esticar: na NVIDIA, em **Ajustar o tamanho e a posição da área de trabalho**, use escala **Tela inteira**, executada na **GPU**, com **"Substituir o modo de escala definido por jogos e programas"** marcado.

## Configuração

Não precisa configurar nada. A resolução principal escolhida fica salva em `%LOCALAPPDATA%\StretchToggle\settings.json`.

## Instalar

Rode `StretchToggle-Setup-<versão>.exe` e aceite o aviso de administrador.

O app é instalado em `%LOCALAPPDATA%\StretchToggle`, registrado na tarefa agendada `StretchToggle` (inicia com o Windows) e iniciado. Ele também aparece em **Configurações → Aplicativos → Aplicativos instalados** e ganha um atalho no Menu Iniciar, útil para abrir de novo depois de usar **Sair**.

Sem o instalador: clique com o botão direito em `src/Instalar.ps1` → **Executar com o PowerShell**.

## Desinstalar

**Configurações → Aplicativos → Aplicativos instalados → StretchToggle → Desinstalar.** Isso reativa os monitores desativados, remove a tarefa agendada e apaga a pasta.

Se instalou pelo script, rode `%LOCALAPPDATA%\StretchToggle\Desinstalar.ps1`.

## Gerar o instalador

Precisa do [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`winget install JRSoftware.InnoSetup`).

```powershell
powershell -ExecutionPolicy Bypass -File .\installer\build.ps1 -Version 1.0.0
```

O `.exe` sai em `dist\`. O ícone (`installer\StretchToggle.ico`) é gerado por `installer\make-icon.ps1`.

## Log

Menu da bandeja → **Abrir log** (`%LOCALAPPDATA%\StretchToggle\StretchToggle.log`).
