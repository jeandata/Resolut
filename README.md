<div align="center">

<img src="assets/icon.png" width="96" alt="Resolut">

# Resolut

<a href="https://github.com/jeandata/Resolut/releases/latest/download/Resolut-Setup.exe"><img src="assets/download-windows.svg" alt="Download for Windows" height="60"></a>

<sub><a href="https://github.com/jeandata/Resolut/releases">Todas as versões</a></sub>

<br><br>

[![release](https://img.shields.io/github/v/release/jeandata/Resolut?label=release&color=2b7bb9)](https://github.com/jeandata/Resolut/releases/latest)
[![downloads](https://img.shields.io/github/downloads/jeandata/Resolut/total?label=downloads&color=4c1&cacheSeconds=3600)](https://github.com/jeandata/Resolut/releases)
[![platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-2b7bb9)](#requisitos)

</div>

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

Não precisa configurar nada. A resolução principal escolhida fica salva em `C:\Program Files\Resolut\settings.json`.

## Instalar

Rode `Resolut-Setup-<versão>.exe` e aceite o aviso de administrador.

O app é instalado em `C:\Program Files\Resolut`, registrado na tarefa agendada `Resolut` (inicia com o Windows) e iniciado. Ele também aparece em **Configurações → Aplicativos → Aplicativos instalados** e ganha um atalho no Menu Iniciar, útil para abrir de novo depois de usar **Sair**.

Sem o instalador: clique com o botão direito em `src/Instalar.ps1` → **Executar com o PowerShell**.

### Baixe só daqui

O único lugar oficial do Resolut é este repositório ([Releases](https://github.com/jeandata/Resolut/releases)). Não instale cópias enviadas por outras pessoas ou outros sites.

Para conferir que o arquivo é o original, compare o SHA-256 dele com o que aparece ao lado do arquivo na página da Release:

```powershell
Get-FileHash .\Resolut-Setup.exe -Algorithm SHA256
```

O instalador não tem assinatura digital, então o Windows SmartScreen avisa na primeira execução: **Mais informações → Executar assim mesmo**.

## Desinstalar

**Configurações → Aplicativos → Aplicativos instalados → Resolut → Desinstalar.** Isso reativa os monitores desativados, remove a tarefa agendada e apaga a pasta.

Se instalou pelo script, rode `C:\Program Files\Resolut\Desinstalar.ps1`.

## Atualizações

O app procura versão nova nas [Releases do GitHub](https://github.com/jeandata/Resolut/releases) uma vez por dia (30 segundos depois de iniciar, se a última busca tiver mais de 24 horas). Quando encontra, avisa na tela e mostra **⬆ Atualizar para a versão X** no topo do menu do clique direito. Um clique baixa o instalador, confere o SHA-256 informado pelo GitHub e instala em silêncio; o app reinicia sozinho na versão nova.

Para buscar na hora: clique direito → **Buscar atualizações**. Se houver versão nova, ela já é baixada (com barra de progresso) e instalada.

## Publicar uma versão nova

1. Aumente `$AppVersion` no topo de `src/Resolut.ps1` (ex.: `1.1.0` → `1.2.0`).
2. Gere o instalador (precisa do [Inno Setup 6](https://jrsoftware.org/isinfo.php): `winget install JRSoftware.InnoSetup`):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\installer\build.ps1
   ```

3. Crie a Release com a tag igual à versão e anexe o `.exe` de `dist\`:

   ```powershell
   gh release create v1.2.0 dist\Resolut-Setup-1.2.0.exe dist\Resolut-Setup.exe --title "Resolut 1.2.0" --notes "O que mudou"
   ```

Anexe os dois arquivos que o `build.ps1` gera: `Resolut-Setup-<versão>.exe` é o que a atualização automática procura, e `Resolut-Setup.exe` (mesmo arquivo, nome fixo) é o que o botão **Download for Windows** baixa direto. O ícone (`installer\Resolut.ico`) é gerado por `installer\make-icon.ps1`.

## Log

Menu da bandeja → **Abrir log** (`C:\Program Files\Resolut\Resolut.log`).
