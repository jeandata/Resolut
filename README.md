<div align="center">

<img src="assets/icon.png" width="96" alt="Resolut">

# Resolut

Troque entre a resolução normal do seu monitor e a sua resolução esticada (ex.: 1280x882 no Valorant) **com um clique**, direto da bandeja do Windows.

<a href="https://github.com/jeandata/Resolut/releases/latest/download/Resolut-Setup.exe"><img src="assets/download-windows.svg" alt="Download for Windows" height="60"></a>

<sub><a href="https://github.com/jeandata/Resolut/releases">Todas as versões</a></sub>

<br><br>

[![release](https://img.shields.io/github/v/release/jeandata/Resolut?label=release&color=2b7bb9)](https://github.com/jeandata/Resolut/releases/latest)
[![downloads](https://img.shields.io/github/downloads/jeandata/Resolut/total?label=downloads&color=4c1&cacheSeconds=3600)](https://github.com/jeandata/Resolut/releases)
[![platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-2b7bb9)](#requisitos)

</div>

## Como usar

O Resolut fica na bandeja, ao lado do relógio, como um ícone de monitor.

- **Clique esquerdo:** troca para a sua **resolução estendida** principal. Clicando de novo, volta para a **resolução oficial** do monitor.
- **Clique direito:** abre o menu para escolher outra resolução estendida como principal, buscar atualizações e mais.

<p align="center">
  <img src="assets/menu.png" alt="Menu do Resolut" height="190">
</p>

Enquanto troca, um aviso na tela mostra para qual resolução está indo. Ele não tira o foco do jogo.

<p align="center">
  <img src="assets/aviso.png" alt="Aviso de troca de resolução" width="380">
</p>

Na bandeja, o ícone é um monitor em linhas. Quando a resolução estendida está ativa, aparecem setas vermelhas dentro dele.

## Requisitos

- Windows 10 ou 11, com uma **conta de administrador** (desativar monitores no Gerenciador de Dispositivos exige isso).
- A resolução esticada precisa existir como **resolução personalizada** no driver de vídeo. O Resolut encontra sozinho as que você criou; ele não cria resoluções.

### Criar a resolução esticada (NVIDIA)

1. Em **Painel de Controle da NVIDIA → Gerenciar configurações 3D**, deixe **Fatores de DSR** desligado (com DSR ligado, o painel não deixa criar resoluções).
2. Em **Mudar resolução → Personalizar → Criar resolução personalizada**, crie a resolução (ex.: 1280x882) com a taxa de atualização do seu monitor.
3. Em **Ajustar o tamanho e a posição da área de trabalho**, escolha **Tela inteira**, executada na **GPU**, e marque **"Substituir o modo de escala definido por jogos e programas"**. Sem isso, a imagem fica com barras pretas em vez de esticar.

Depois de criar ou apagar uma resolução, use **clique direito → Recarregar resoluções**.

## Instalar

1. Baixe pelo botão **Download for Windows** acima.
2. Rode o `Resolut-Setup.exe` e aceite o aviso de administrador.
   - O instalador não tem assinatura digital, então o Windows SmartScreen pode avisar: **Mais informações → Executar assim mesmo**.
3. Pronto: o ícone aparece na bandeja e o Resolut passa a iniciar junto com o Windows.

### Baixe só daqui

O único lugar oficial do Resolut é este repositório ([Releases](https://github.com/jeandata/Resolut/releases)). Não instale cópias enviadas por outras pessoas ou por outros sites.

Para conferir que o arquivo é o original, compare o SHA-256 dele com o que aparece ao lado do arquivo na página da Release:

```powershell
Get-FileHash .\Resolut-Setup.exe -Algorithm SHA256
```

## Atualizações

- Uma vez por dia, o Resolut verifica se saiu versão nova e avisa na tela.
- **Clique direito → Buscar atualizações** procura na hora e, se houver versão nova, já baixa e instala, com barra de progresso. O app reinicia sozinho na versão nova.
- Antes de instalar, o Resolut confere o SHA-256 do arquivo baixado. Se não conferir, ele não instala.

<p align="center">
  <img src="assets/atualizando.png" alt="Baixando atualização" width="380">
</p>

## Desinstalar

**Configurações → Aplicativos → Aplicativos instalados → Resolut → Desinstalar.** Isso reativa os monitores, remove a inicialização com o Windows e apaga a pasta do app.

## O que o Resolut faz no seu PC

Para você saber exatamente o que está instalando:

- Fica instalado em `C:\Program Files\Resolut`, uma pasta que só administrador consegue alterar.
- Inicia junto com o Windows por uma **tarefa agendada** que roda como administrador, para não pedir confirmação a cada login. É por isso que ele precisa ficar numa pasta protegida.
- Ao aplicar a resolução estendida, **desativa só os monitores** no Gerenciador de Dispositivos; ao voltar, reativa os mesmos monitores.
- A única conexão com a internet é com o GitHub, para procurar atualizações. O Resolut não coleta nem envia nenhum dado seu.
- Guarda as configurações e o log em `C:\Program Files\Resolut` (clique direito → **Abrir log**).
- O código é aberto: tudo o que ele faz está em [`src/Resolut.ps1`](src/Resolut.ps1).

## Como a detecção funciona

- **Resolução oficial:** a resolução preferida que o monitor informa (EDID), com a maior taxa de atualização disponível nela.
- **Resoluções estendidas:** modos que o Windows oferece e que o monitor não declara no EDID.
  - Com placa **NVIDIA**, só entram as que estão na lista de resoluções personalizadas do driver.
  - Com outras placas, são descartados os modos comuns que os drivers adicionam sozinhos (TV, underscan etc.).
- Com os monitores desativados o Windows não informa o EDID, então o Resolut usa a última detecção salva.

## Para desenvolvedores

<details>
<summary>Gerar o instalador e publicar uma versão</summary>

1. Aumente `$AppVersion` no topo de `src/Resolut.ps1` (ex.: `1.1.2` → `1.2.0`).
2. Gere o instalador (precisa do [Inno Setup 6](https://jrsoftware.org/isinfo.php): `winget install JRSoftware.InnoSetup`):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\installer\build.ps1
   ```

3. Crie a Release com a tag igual à versão e anexe os dois arquivos de `dist\`:

   ```powershell
   gh release create v1.2.0 dist\Resolut-Setup-1.2.0.exe dist\Resolut-Setup.exe --title "Resolut 1.2.0" --notes "O que mudou"
   ```

`Resolut-Setup-<versão>.exe` é o que a atualização automática procura, e `Resolut-Setup.exe` (mesmo arquivo, nome fixo) é o que o botão **Download for Windows** baixa. O ícone (`installer\Resolut.ico`) é gerado por `installer\make-icon.ps1`.

Sem o instalador: clique com o botão direito em `src/Instalar.ps1` → **Executar com o PowerShell**. Para remover, rode `C:\Program Files\Resolut\Desinstalar.ps1`.

</details>
