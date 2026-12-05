# StretchToggle

App de bandeja para Windows que alterna, com um clique, entre uma **resolução esticada** (para jogos como Valorant) e a **resolução normal** do monitor.

- **Modo esticado:** desativa os monitores no Gerenciador de Dispositivos e muda a tela para a resolução personalizada.
- **Modo normal:** reativa os mesmos monitores e volta para a resolução nativa.
- Inicia junto com o Windows (tarefa agendada com privilégio de administrador, sem aviso do UAC a cada login).
- Duplo clique no ícone alterna os modos. O ícone fica vermelho com setas no modo esticado e cinza no normal.

## Requisitos

- Windows 10/11 com PowerShell 5.1 (já vem no Windows).
- A resolução esticada precisa existir como resolução personalizada no driver de vídeo (ex.: **Painel de Controle da NVIDIA → Mudar resolução → Personalizar**). Para isso, os fatores de **DSR** precisam estar desligados.
- Para a imagem realmente esticar: na NVIDIA, em **Ajustar o tamanho e a posição da área de trabalho**, use escala **Tela inteira**, executada na **GPU**, com **"Substituir o modo de escala definido por jogos e programas"** marcado.

## Configuração

No início de [`src/StretchToggle.ps1`](src/StretchToggle.ps1):

```powershell
$Stretched = @{ Width = 1280; Height = 882;  Hz = 360 }
$Normal    = @{ Width = 1920; Height = 1080; Hz = 360 }
```

## Instalar

Clique com o botão direito em `src/Instalar.ps1` → **Executar com o PowerShell** e aceite o aviso de administrador.

Ou, num terminal:

```powershell
powershell -ExecutionPolicy Bypass -File .\src\Instalar.ps1
```

O app é copiado para `%LOCALAPPDATA%\StretchToggle`, registrado na tarefa agendada `StretchToggle` e iniciado.

## Desinstalar

Rode `%LOCALAPPDATA%\StretchToggle\Desinstalar.ps1`. Ele reativa os monitores desativados, remove a tarefa agendada e apaga a pasta.

## Log

Menu da bandeja → **Abrir log** (`%LOCALAPPDATA%\StretchToggle\StretchToggle.log`).
