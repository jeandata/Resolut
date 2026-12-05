# Resolut - ícone na bandeja que alterna entre as suas resoluções personalizadas e a resolução padrão do PC.
#   Clique esquerdo: aplica a resolução personalizada principal (a última usada) ou, se já estiver nela,
#                    volta para a padrão.
#   Clique direito:  lista as resoluções personalizadas encontradas; escolher uma aplica e a torna principal.
#   Ao aplicar uma personalizada, os monitores são desativados no Gerenciador de Dispositivos; ao voltar,
#   são reativados.
# Precisa rodar como administrador (desativar dispositivos exige isso).

$ErrorActionPreference = 'Stop'
$AppVersion   = '1.1.3'               # versão do app; o installer\build.ps1 lê daqui
$UpdateRepo   = 'jeandata/Resolut'    # Releases do GitHub onde saem as atualizações
$AppDir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$StateFile    = Join-Path $AppDir 'disabled-monitors.txt'
$SettingsFile = Join-Path $AppDir 'settings.json'
$LogFile      = Join-Path $AppDir 'Resolut.log'

# ---------------- Proteção do ambiente ----------------
# O app roda como administrador sem UAC (tarefa agendada). Nada que ele carrega pode vir de
# pastas que o usuário (ou um programa malicioso sem privilégio) consegue alterar:
# 1) Módulos do PowerShell: por padrão a pasta Documentos do usuário vem PRIMEIRO; um módulo
#    falso "PnpDevice" ali rodaria como administrador. Só as pastas do sistema.
$env:PSModulePath = "$env:ProgramFiles\WindowsPowerShell\Modules;$env:SystemRoot\System32\WindowsPowerShell\v1.0\Modules"
# 2) Add-Type compila o C# numa pasta temporária e carrega a DLL de lá. Usa uma pasta
#    dentro da instalação (só administrador altera) em vez do %TEMP% do usuário.
$SafeTemp = Join-Path $AppDir 'tmp'
try {
    New-Item -ItemType Directory -Force $SafeTemp -ErrorAction Stop | Out-Null
    Get-ChildItem $SafeTemp -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $env:TEMP = $SafeTemp; $env:TMP = $SafeTemp
} catch {}

# Modos que drivers costumam oferecer por conta própria (TV/underscan) e que não são personalizados.
# Só usados quando não há driver NVIDIA para dizer quais são as personalizadas.
$NonCustomModes = @('640x480','720x400','720x480','720x576','800x600','1024x768','1152x864','1176x664',
                    '1280x720','1280x768','1280x800','1280x1024','1360x768','1366x768','1440x900',
                    '1600x900','1600x1024','1600x1200','1680x1050','1768x992','1920x1200','1920x1440')

function Write-Log([string]$msg) {
    try { Add-Content -Path $LogFile -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $msg) -Encoding UTF8 } catch {}
}

# Uma instância só.
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Global\ResolutTray', [ref]$created)
if (-not $created) { exit }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class Display {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int dmFields;
        public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int ChangeDisplaySettingsEx(string deviceName, ref DEVMODE devMode, IntPtr hwnd, int flags, IntPtr lParam);

    const int ENUM_CURRENT_SETTINGS = -1;
    const int DM_PELSWIDTH = 0x80000, DM_PELSHEIGHT = 0x100000, DM_DISPLAYFREQUENCY = 0x400000;
    const int CDS_UPDATEREGISTRY = 0x1, CDS_TEST = 0x2;

    static DEVMODE New() { var d = new DEVMODE(); d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE)); return d; }

    public static int[] Current() {
        var d = New();
        EnumDisplaySettings(null, ENUM_CURRENT_SETTINGS, ref d);
        return new[] { d.dmPelsWidth, d.dmPelsHeight, d.dmDisplayFrequency };
    }

    // Todos os modos do monitor principal: largura, altura, Hz (sem repetição).
    public static List<int[]> Modes() {
        var list = new List<int[]>();
        var seen = new HashSet<string>();
        var d = New();
        for (int i = 0; EnumDisplaySettings(null, i, ref d); i++) {
            string key = d.dmPelsWidth + "x" + d.dmPelsHeight + "@" + d.dmDisplayFrequency;
            if (seen.Add(key)) list.Add(new[] { d.dmPelsWidth, d.dmPelsHeight, d.dmDisplayFrequency });
        }
        return list;
    }

    // 0 = ok, 1 = precisa reiniciar, negativo = falhou.
    public static int Set(int w, int h, int hz, bool testOnly) {
        var d = New();
        EnumDisplaySettings(null, ENUM_CURRENT_SETTINGS, ref d);
        d.dmPelsWidth = w; d.dmPelsHeight = h; d.dmDisplayFrequency = hz;
        d.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY;
        return ChangeDisplaySettingsEx(null, ref d, IntPtr.Zero, testOnly ? CDS_TEST : CDS_UPDATEREGISTRY, IntPtr.Zero);
    }
}
'@

# ---------------- Configurações salvas ----------------
function Read-Settings {
    $s = $null
    if (Test-Path $SettingsFile) {
        try { $s = Get-Content $SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { Write-Log "settings.json inválido, recriando." }
    }
    if (-not $s) { $s = [pscustomobject]@{} }
    foreach ($name in 'Principal', 'Native') { if (-not ($s.PSObject.Properties.Name -contains $name)) { $s | Add-Member $name $null } }
    if (-not ($s.PSObject.Properties.Name -contains 'Customs')) { $s | Add-Member Customs @() }
    $s.Customs = @($s.Customs | Where-Object { $_ })
    return $s
}
function Save-Settings {
    try { $Settings | ConvertTo-Json -Depth 4 | Set-Content -Path $SettingsFile -Encoding UTF8 } catch { Write-Log "Falha ao salvar settings: $($_.Exception.Message)" }
}
function New-Res([int]$w, [int]$h, [int]$hz) { [pscustomobject]@{ W = $w; H = $h; Hz = $hz } }
function Format-Res($r) { if ($r) { "$($r.W)x$($r.H) @ $($r.Hz) Hz" } else { '?' } }

# ---------------- Detecção ----------------
function Get-AllModes { [Display]::Modes() | ForEach-Object { New-Res $_[0] $_[1] $_[2] } }

function Get-MaxHz($modes, [int]$w, [int]$h) {
    ($modes | Where-Object { $_.W -eq $w -and $_.H -eq $h } | Measure-Object Hz -Maximum).Maximum
}

# Resoluções que o próprio monitor declara (EDID) e a preferida dele (= resolução nativa).
function Get-MonitorInfo {
    $m = @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorListedSupportedSourceModes -ErrorAction SilentlyContinue)
    if ($m.Count -eq 0) { return $null }
    $sizes = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($x in $m) { foreach ($sm in $x.MonitorSourceModes) { [void]$sizes.Add("$($sm.HorizontalActivePixels)x$($sm.VerticalActivePixels)") } }
    $p = $m[0].MonitorSourceModes[$m[0].PreferredMonitorSourceModeIndex]
    return @{ Sizes = $sizes; NativeW = [int]$p.HorizontalActivePixels; NativeH = [int]$p.VerticalActivePixels }
}

# Com placa NVIDIA, o driver guarda as resoluções personalizadas no valor CustomDisplay.
# Retorna $null se não houver NVIDIA, ou o conjunto "LxA" encontrado (pode ser vazio).
function Get-NvidiaCustomSizes {
    $keys = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Video' -ErrorAction SilentlyContinue |
            ForEach-Object { Get-ChildItem $_.PSPath -ErrorAction SilentlyContinue }
    $isNvidia = $false
    $sizes = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($k in $keys) {
        $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
        if (-not $p -or -not ($p.PSObject.Properties.Name -contains 'NV_Modes')) { continue }
        $isNvidia = $true
        $b = $p.CustomDisplay
        if (-not ($b -is [byte[]])) { continue }
        for ($i = 0; $i + 8 -le $b.Length; $i += 4) {
            $w = [BitConverter]::ToUInt32($b, $i); $h = [BitConverter]::ToUInt32($b, $i + 4)
            if ($w -ge 320 -and $w -le 16384 -and $h -ge 200 -and $h -le 16384) { [void]$sizes.Add("${w}x${h}") }
        }
    }
    if ($isNvidia) { return ,$sizes } else { return $null }
}

# Atualiza a resolução padrão e a lista de personalizadas. Com os monitores desativados o Windows
# não informa o EDID, então nesse caso mantém o que foi salvo da última vez.
function Update-Detection {
    if (Test-Path $StateFile) { return }
    $info = Get-MonitorInfo
    if (-not $info) { Write-Log 'EDID indisponível; mantendo a detecção salva.'; return }
    $modes = @(Get-AllModes)

    $nativeHz = Get-MaxHz $modes $info.NativeW $info.NativeH
    if ($nativeHz) { $Settings.Native = New-Res $info.NativeW $info.NativeH $nativeHz }

    $nv = Get-NvidiaCustomSizes
    $customs = @()
    foreach ($g in ($modes | Group-Object { "$($_.W)x$($_.H)" })) {
        $size = $g.Name
        if ($info.Sizes.Contains($size)) { continue }                                    # o monitor já suporta
        if ($size -eq "$($info.NativeW)x$($info.NativeH)") { continue }
        if ($null -ne $nv) { if (-not $nv.Contains($size)) { continue } }                 # NVIDIA: só as criadas
        elseif ($NonCustomModes -contains $size) { continue }
        $r = $g.Group | Sort-Object Hz -Descending | Select-Object -First 1
        $customs += New-Res $r.W $r.H $r.Hz
    }
    $Settings.Customs = @($customs | Sort-Object @{ e = { $_.W * $_.H } } -Descending)
    $names = ($Settings.Customs | ForEach-Object { Format-Res $_ }) -join ', '
    Write-Log "Padrão: $(Format-Res $Settings.Native). Personalizadas: $(if ($names) { $names } else { 'nenhuma' })."
    Save-Settings
}

function Get-Principal {
    $c = @($Settings.Customs)
    if ($Settings.Principal) {
        $m = $c | Where-Object { $_.W -eq $Settings.Principal.W -and $_.H -eq $Settings.Principal.H } | Select-Object -First 1
        if ($m) { return $m }
    }
    return ($c | Select-Object -First 1)
}

function Test-IsCustom {
    $cur = [Display]::Current()
    if ($Settings.Native) { return -not ($cur[0] -eq $Settings.Native.W -and $cur[1] -eq $Settings.Native.H) }
    return (Test-Path $StateFile)
}

# ---------------- Monitores ----------------
function Disable-Monitors {
    $mons = @(Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue | Where-Object Status -eq 'OK')
    if ($mons.Count -eq 0) { return }
    $previous = @(if (Test-Path $StateFile) { Get-Content $StateFile })
    ($previous + @($mons.InstanceId) | Select-Object -Unique) | Set-Content -Path $StateFile -Encoding UTF8
    foreach ($m in $mons) {
        Disable-PnpDevice -InstanceId $m.InstanceId -Confirm:$false
        Write-Log "Monitor desativado: $($m.FriendlyName) [$($m.InstanceId)]"
    }
}

function Enable-Monitors {
    $ids = @(if (Test-Path $StateFile) { Get-Content $StateFile | Where-Object { $_ } })
    # Só reativa o que for monitor (o arquivo de estado é só uma lista de IDs).
    $ids = @($ids | Where-Object { $_ -and (Get-PnpDevice -InstanceId $_ -ErrorAction SilentlyContinue).Class -eq 'Monitor' })
    $ids += @(Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue |
              Where-Object { $_.ConfigManagerErrorCode -eq 22 } | ForEach-Object InstanceId)
    foreach ($id in ($ids | Select-Object -Unique)) {
        try { Enable-PnpDevice -InstanceId $id -Confirm:$false; Write-Log "Monitor reativado: [$id]" }
        catch { Write-Log "Falha ao reativar [$id]: $($_.Exception.Message)" }
    }
    Remove-Item $StateFile -ErrorAction SilentlyContinue
}

function Set-Resolution($r) {
    # A lista de modos pode mudar com os monitores desativados: usa a maior taxa disponível se a salva sumiu.
    $hz = $r.Hz
    $avail = Get-MaxHz @(Get-AllModes) $r.W $r.H
    if ($avail -and -not (Get-AllModes | Where-Object { $_.W -eq $r.W -and $_.H -eq $r.H -and $_.Hz -eq $hz })) { $hz = $avail }
    $code = [Display]::Set($r.W, $r.H, $hz, $false)
    Write-Log "Resolução $($r.W)x$($r.H)@$hz -> código $code"
    if ($code -lt 0) { throw "o Windows recusou $($r.W)x$($r.H) a $hz Hz (código $code)" }
}

# ---------------- Ações ----------------
$script:Busy = $false
$script:LastAction = [DateTime]::MinValue

function Invoke-Guarded([scriptblock]$action) {
    if ($script:Busy -or ([DateTime]::Now - $script:LastAction).TotalMilliseconds -lt 1500) { return }
    $script:Busy = $true
    try { & $action } finally { $script:Busy = $false; $script:LastAction = [DateTime]::Now; Update-Tray }
}

function Enter-Custom($r) {
    Invoke-Guarded {
        try {
            Show-Osd 'Trocando para a resolução estendida...' (Format-Res $r) 0 $true
            Disable-Monitors
            Start-Sleep -Milliseconds 1500
            Set-Resolution $r
            $Settings.Principal = $r
            Save-Settings
            Show-Osd 'Resolução estendida aplicada' (Format-Res $r) 2500 $true
        } catch {
            Write-Log "ERRO ao aplicar $(Format-Res $r): $($_.Exception.Message)"
            Show-Osd "Não deu para aplicar $($r.W)x$($r.H)" $_.Exception.Message 6000 $true $true
        }
    }
}

function Exit-Custom {
    Invoke-Guarded {
        try {
            Show-Osd 'Voltando para a resolução oficial...' $(if ($Settings.Native) { Format-Res $Settings.Native } else { 'padrão do PC' }) 0 $false
            Enable-Monitors
            Start-Sleep -Milliseconds 1500
            if (-not $Settings.Native) { Update-Detection }
            if (-not $Settings.Native) { throw 'resolução padrão desconhecida' }
            Set-Resolution $Settings.Native
            Update-Detection
            Show-Osd 'Resolução oficial aplicada' (Format-Res $Settings.Native) 2500 $false
        } catch {
            Write-Log "ERRO ao voltar ao padrão: $($_.Exception.Message)"
            Show-Osd 'Não deu para voltar à resolução oficial' $_.Exception.Message 6000 $false $true
        }
    }
}

function Switch-Mode {
    if (Test-IsCustom) { Exit-Custom; return }
    $p = Get-Principal
    if ($p) { Enter-Custom $p }
    else { Show-Osd 'Nenhuma resolução estendida encontrada' 'Crie uma no painel da placa de vídeo' 5000 $false $true }
}

# ---------------- Bandeja ----------------
function New-TrayIcon([bool]$custom, [bool]$onDark = $false) {
    # Monitor em linhas (estilo dos ícones da bandeja). Linhas brancas na barra
    # escura, quase pretas na clara. Na personalizada, setas vermelhas de "esticar".
    # $onDark força linhas brancas (usado no aviso na tela, que tem fundo escuro).
    $light = $false
    if (-not $onDark) {
        try { $light = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).SystemUsesLightTheme -eq 1 } catch {}
    }
    $lineColor = if ($light) { [System.Drawing.Color]::FromArgb(32, 32, 32) } else { [System.Drawing.Color]::White }

    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.PixelOffsetMode = 'Half'
    $pen = New-Object System.Drawing.Pen $lineColor, 2
    $g.DrawRectangle($pen, 3, 5, 26, 18)                                                  # tela
    $g.FillRectangle((New-Object System.Drawing.SolidBrush $lineColor), 14, 24, 4, 3)     # haste
    $g.DrawLine($pen, 9, 27, 23, 27)                                                      # base
    if ($custom) {
        $acc = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 70, 85)), 2
        $acc.StartCap = 'Round'; $acc.EndCap = 'Round'
        $g.DrawLine($acc, 8, 14, 24, 14)
        $g.DrawLine($acc, 8, 14, 12, 10); $g.DrawLine($acc, 8, 14, 12, 18)
        $g.DrawLine($acc, 24, 14, 20, 10); $g.DrawLine($acc, 24, 14, 20, 18)
    }
    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$tray.ContextMenuStrip = $menu

# ---------------- Aviso na tela (OSD) ----------------
# Janela pequena acima da barra de tarefas, como o aviso de volume do Windows.
# Não rouba o foco (não atrapalha jogo nem o que estiver digitando).
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -WarningAction SilentlyContinue -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public class OsdForm : Form {
    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008;   // NOACTIVATE | TOOLWINDOW | TOPMOST
            return cp;
        }
    }
    protected override void OnHandleCreated(EventArgs e) {
        base.OnHandleCreated(e);
        int round = 2;   // cantos arredondados no Windows 11
        try { DwmSetWindowAttribute(Handle, 33, ref round, 4); } catch { }
    }
}
'@

$osd = New-Object OsdForm
$osd.FormBorderStyle = 'None'
$osd.ShowInTaskbar = $false
$osd.TopMost = $true
$osd.StartPosition = 'Manual'
$osd.BackColor = [System.Drawing.Color]::FromArgb(32, 32, 36)
$osd.Size = New-Object System.Drawing.Size 380, 84
$osd.Opacity = 0.96

$osdIcon = New-Object System.Windows.Forms.PictureBox
$osdIcon.SetBounds(18, 22, 40, 40)
$osdIcon.SizeMode = 'Zoom'
$osd.Controls.Add($osdIcon)

$osdTitle = New-Object System.Windows.Forms.Label
$osdTitle.SetBounds(70, 16, 300, 20)
$osdTitle.ForeColor = [System.Drawing.Color]::FromArgb(170, 170, 180)
$osdTitle.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
$osd.Controls.Add($osdTitle)

$osdText = New-Object System.Windows.Forms.Label
$osdText.SetBounds(70, 38, 300, 30)
$osdText.ForeColor = [System.Drawing.Color]::White
$osdText.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
$osd.Controls.Add($osdText)

# Barra de progresso fina embaixo do texto (usada no download da atualização).
$osdTrack = New-Object System.Windows.Forms.Panel
$osdTrack.SetBounds(70, 72, 290, 4)
$osdTrack.BackColor = [System.Drawing.Color]::FromArgb(70, 70, 78)
$osdTrack.Visible = $false
$osdFill = New-Object System.Windows.Forms.Panel
$osdFill.SetBounds(0, 0, 0, 4)
$osdFill.BackColor = [System.Drawing.Color]::FromArgb(255, 70, 85)
$osdTrack.Controls.Add($osdFill)
$osd.Controls.Add($osdTrack)

$osdTimer = New-Object System.Windows.Forms.Timer
$osdTimer.add_Tick({ $osdTimer.Stop(); $osd.Hide() })

# Mostra a barra com a fração concluída (0 a 1) e, se informado, troca o texto principal.
function Set-OsdProgress([double]$fraction, [string]$text = $null) {
    # 0.0/1.0 (e não 0/1): com inteiros o PowerShell usa Math.Min(int,int) e arredonda 0,6 para 1.
    $fraction = [Math]::Max(0.0, [Math]::Min(1.0, $fraction))
    $osdTrack.Visible = $true
    $osdFill.Width = [int]($osdTrack.Width * $fraction)
    if ($text) { $osdText.Text = $text }
    $osd.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
}

function Show-Osd([string]$title, [string]$text, [int]$hideAfterMs = 0, [bool]$custom = $true, [bool]$isError = $false) {
    $osdTimer.Stop()
    $osdTrack.Visible = $false
    $osdTitle.Text = $title
    $osdText.Text = $text
    $osdTitle.ForeColor = if ($isError) { [System.Drawing.Color]::FromArgb(255, 110, 120) } else { [System.Drawing.Color]::FromArgb(170, 170, 180) }
    $osdIcon.Image = (New-TrayIcon $custom $true).ToBitmap()
    # Reposiciona sempre: a área da tela muda quando a resolução muda.
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $osd.Location = New-Object System.Drawing.Point ([int]($wa.Left + ($wa.Width - $osd.Width) / 2)), ($wa.Bottom - $osd.Height - 24)
    if (-not $osd.Visible) { $osd.Show() }
    $osd.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    if ($hideAfterMs -gt 0) { $osdTimer.Interval = $hideAfterMs; $osdTimer.Start() }
}

function Update-Tray {
    $custom = Test-IsCustom
    $cur = [Display]::Current()
    $tray.Icon = New-TrayIcon $custom
    $text = "Resolut: $($cur[0])x$($cur[1]) @ $($cur[2]) Hz" + $(if ($custom) { ' (estendida)' } else { ' (oficial)' })
    $tray.Text = $text.Substring(0, [Math]::Min(63, $text.Length))   # limite do Windows
}

function Add-MenuItem([string]$text, [scriptblock]$onClick, $tag = $null, [bool]$enabled = $true, [bool]$bold = $false, [bool]$checked = $false) {
    $item = New-Object System.Windows.Forms.ToolStripMenuItem $text
    $item.Enabled = $enabled
    $item.Checked = $checked
    $item.Tag = $tag
    if ($bold) { $item.Font = New-Object System.Drawing.Font($menu.Font, [System.Drawing.FontStyle]::Bold) }
    if ($onClick) { $item.add_Click($onClick) }
    [void]$menu.Items.Add($item)
}

function Add-MenuHeader([string]$text) {
    # Título de seção: texto em negrito e cinza, não clicável.
    $h = New-Object System.Windows.Forms.ToolStripLabel $text
    $h.Font = New-Object System.Drawing.Font($menu.Font, [System.Drawing.FontStyle]::Bold)
    $h.ForeColor = [System.Drawing.SystemColors]::GrayText
    $h.Padding = New-Object System.Windows.Forms.Padding 0, 4, 0, 0
    [void]$menu.Items.Add($h)
}

function Build-Menu {
    $menu.Items.Clear()
    $custom = Test-IsCustom
    $cur = [Display]::Current()
    $principal = Get-Principal

    if ($script:Update) {
        Add-MenuItem "⬆  Atualizar para a versão $($script:Update.Version)" { Install-Update } $null $true $true
        [void]$menu.Items.Add('-')
    }

    # ✓ marca a resolução em uso; "(principal)" é a que o clique esquerdo aplica.
    Add-MenuHeader 'Resolução oficial'
    if ($Settings.Native) {
        Add-MenuItem (Format-Res $Settings.Native) { if (Test-IsCustom) { Exit-Custom } } $null $true $false (-not $custom)
    } else {
        Add-MenuItem 'não detectada' $null $null $false
    }
    [void]$menu.Items.Add('-')
    Add-MenuHeader 'Resolução estendida'
    if (@($Settings.Customs).Count -eq 0) {
        Add-MenuItem 'nenhuma encontrada' $null $null $false
    } else {
        foreach ($r in $Settings.Customs) {
            $isPrincipal = $principal -and $r.W -eq $principal.W -and $r.H -eq $principal.H
            $isCurrent = $cur[0] -eq $r.W -and $cur[1] -eq $r.H
            $label = (Format-Res $r) + $(if ($isPrincipal) { '   (principal)' } else { '' })
            $onClick = {
                param($s, $e)
                $c = [Display]::Current()
                if ($c[0] -eq $s.Tag.W -and $c[1] -eq $s.Tag.H) { $Settings.Principal = $s.Tag; Save-Settings }
                else { Enter-Custom $s.Tag }
            }
            Add-MenuItem $label $onClick $r $true $isPrincipal $isCurrent
        }
    }
    [void]$menu.Items.Add('-')
    Add-MenuItem "Buscar atualizações (versão $AppVersion)" { Find-Update -Manual $true }
    Add-MenuItem 'Recarregar resoluções' { Update-Detection; Update-Tray; Show-Osd 'Lista atualizada' "Oficial $($Settings.Native.W)x$($Settings.Native.H) · $(@($Settings.Customs).Count) estendida(s)" 3000 $false } $null (-not (Test-Path $StateFile))
    # Abre pelo Explorer (sem privilégio): um Bloco de Notas aberto daqui seria administrador.
    Add-MenuItem 'Abrir log' { if (Test-Path $LogFile) { Start-Process "$env:SystemRoot\explorer.exe" "`"$LogFile`"" } }
    Add-MenuItem 'Sair' { $tray.Visible = $false; [System.Windows.Forms.Application]::Exit() }
}

# ---------------- Atualização automática ----------------
# Consulta a última Release do GitHub. Se houver versão nova, avisa e oferece no menu.
# Instalar = baixar o Setup.exe da Release, conferir o SHA-256 e rodar em modo silencioso;
# o instalador fecha esta instância e inicia a nova.
$script:Update = $null
$script:UpdateNotified = ''
$UpdateCheckFile = Join-Path $AppDir 'last-update-check.txt'
function Save-UpdateCheck { try { Set-Content $UpdateCheckFile (Get-Date).ToString('o') } catch {} }

function Find-Update([bool]$Manual = $false) {
    if ($Manual) { Show-Osd 'Buscando atualizações...' "Versão atual: $AppVersion" 0 $false }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod "https://api.github.com/repos/$UpdateRepo/releases/latest" -TimeoutSec 10 `
            -Headers @{ 'User-Agent' = 'Resolut-updater'; 'Accept' = 'application/vnd.github+json' }
        Save-UpdateCheck
        $latest = [version]($rel.tag_name.TrimStart('v', 'V'))
        $asset = @($rel.assets | Where-Object { $_.name -match '^Resolut-Setup-\d+(\.\d+){1,3}\.exe$' })[0]
        # Só aceita download do próprio repositório e com SHA-256 informado pelo GitHub.
        if ($asset -and (-not ($asset.browser_download_url -like "https://github.com/$UpdateRepo/releases/download/*") -or
                         -not ($asset.digest -match '^sha256:[0-9a-fA-F]{64}$'))) {
            Write-Log "Atualização ignorada: asset sem SHA-256 ou fora do repositório ($($asset.browser_download_url))."
            $asset = $null
        }
        if ($latest -gt [version]$AppVersion -and $asset) {
            $script:Update = @{ Version = "$latest"; Url = $asset.browser_download_url; Digest = $asset.digest; Name = $asset.name }
            Write-Log "Atualização disponível: $latest"
            if ($Manual) {
                # O usuário pediu para buscar: já atualiza.
                $script:UpdateNotified = "$latest"
                Install-Update
            } elseif ($script:UpdateNotified -ne "$latest") {
                $script:UpdateNotified = "$latest"
                Show-Osd "Atualização disponível: versão $latest" 'Clique direito no ícone → Atualizar' 6000 $false
            }
        } else {
            $script:Update = $null
            if ($Manual) { Show-Osd 'Você já tem a versão mais recente' "Versão $AppVersion" 3000 $false }
        }
    } catch {
        $status = try { [int]$_.Exception.Response.StatusCode } catch { 0 }
        if ($status -eq 404) {   # repositório ainda sem nenhuma Release publicada
            Save-UpdateCheck
            $script:Update = $null
            if ($Manual) { Show-Osd 'Você já tem a versão mais recente' "Versão $AppVersion" 3000 $false }
            return
        }
        Write-Log "Falha ao procurar atualização: $($_.Exception.Message)"
        if ($Manual) { Show-Osd 'Não deu para procurar atualização' 'Sem conexão com o GitHub?' 4000 $false $true }
    }
}

# Baixa em partes para mostrar o progresso no aviso da tela.
function Save-Download([string]$url, [string]$file) {
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'Resolut-updater'
    $req.Timeout = 30000
    $req.ReadWriteTimeout = 30000
    $resp = $req.GetResponse()
    try {
        $total = $resp.ContentLength
        $in = $resp.GetResponseStream()
        $out = [System.IO.File]::Create($file)
        try {
            $buf = New-Object byte[] 65536
            $done = 0
            $last = [DateTime]::MinValue
            while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                $out.Write($buf, 0, $n)
                $done += $n
                if (([DateTime]::Now - $last).TotalMilliseconds -ge 80) {
                    $last = [DateTime]::Now
                    $mb = '{0:N1} de {1:N1} MB' -f ($done / 1MB), ($total / 1MB)
                    if ($total -gt 0) { Set-OsdProgress ($done / $total) $mb } else { Set-OsdProgress 0 $mb }
                }
            }
            if ($total -gt 0 -and $done -ne $total) { throw 'download incompleto' }
            Set-OsdProgress 1 ('{0:N1} MB baixados' -f ($done / 1MB))
        } finally { $out.Close(); $in.Close() }
    } finally { $resp.Close() }
}

function Install-Update {
    $u = $script:Update
    if (-not $u) { return }
    Invoke-Guarded {
        try {
            Show-Osd "Baixando a versão $($u.Version)..." 'Conectando...' 0 $false
            # Baixa para dentro da pasta do app (Arquivos de Programas), que só administrador altera:
            # assim nada troca o instalador entre a conferência do SHA-256 e a execução.
            $dir = Join-Path $AppDir 'updates'
            New-Item -ItemType Directory -Force $dir | Out-Null
            Get-ChildItem $dir -Filter '*.exe' -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            $file = Join-Path $dir ([IO.Path]::GetFileName($u.Name))
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            Save-Download $u.Url $file
            # Sem SHA-256 válido, não instala (falha fechada).
            if (-not ($u.Digest -match '^sha256:([0-9a-fA-F]{64})$')) { Remove-Item $file -Force; throw 'a Release não informa o SHA-256' }
            $hash = (Get-FileHash $file -Algorithm SHA256).Hash
            if ($hash -ne $Matches[1].ToUpper()) { Remove-Item $file -Force; throw 'o arquivo baixado não confere (SHA-256)' }
            Write-Log "Instalando atualização $($u.Version) de $file"
            Show-Osd "Instalando a versão $($u.Version)..." 'O app reinicia sozinho' 4000 $false
            # /SILENT: sem perguntas, mas mostra a janela de progresso do instalador.
            Start-Process $file -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-'
            # O instalador encerra este processo e inicia a versão nova.
        } catch {
            Write-Log "ERRO na atualização: $($_.Exception.Message)"
            Show-Osd 'Não deu para atualizar' $_.Exception.Message 6000 $false $true
        }
    }
}

# Verificação automática no máximo uma vez por dia (a data da última fica salva em disco,
# então reiniciar o PC não faz verificar de novo). Fora isso, só pelo menu "Buscar atualizações".
function Test-UpdateDue {
    try { return ((Get-Date) - [DateTime]::Parse((Get-Content $UpdateCheckFile -Raw).Trim())).TotalHours -ge 24 }
    catch { return $true }
}
$updateTimer = New-Object System.Windows.Forms.Timer
$updateTimer.Interval = 30000   # primeira olhada 30 s depois de iniciar; depois de hora em hora
$updateTimer.add_Tick({
    $updateTimer.Interval = 3600 * 1000
    if (-not $script:Busy -and (Test-UpdateDue)) {
        Find-Update
    }
})
$updateTimer.Start()

$menu.add_Opening({ Build-Menu })
$tray.add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Switch-Mode } })

$hadSettings = Test-Path $SettingsFile   # já existia instalação antes desta execução?
$Settings = Read-Settings
Update-Detection
Update-Tray
$tray.Visible = $true
Write-Log "Iniciado (versão $AppVersion)."

# Avisa quando esta é a primeira execução de uma versão nova (depois de atualizar).
$VersionFile = Join-Path $AppDir 'last-version.txt'
$prevVersion = try { (Get-Content $VersionFile -Raw -ErrorAction Stop).Trim() } catch { '' }
if ($prevVersion -ne $AppVersion) {
    if ($prevVersion -or $hadSettings) { Show-Osd 'Resolut atualizado' "Versão $AppVersion" 4000 $false }
    else { Show-Osd 'Resolut instalado' 'Clique no ícone para trocar a resolução' 5000 $false }
}
try { Set-Content $VersionFile $AppVersion } catch {}

# O Windows 11 esconde ícones novos na área oculta (^). Marca o nosso como "sempre visível".
# O Explorer cria a entrada alguns segundos depois do ícone aparecer, por isso tenta algumas vezes.
function Set-TrayPinned {
    $pinned = $false
    Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if ($p.ExecutablePath -like '*\powershell.exe' -and $p.InitialTooltip -like 'Resolut*') {
            if ($p.IsPromoted -ne 1) { Set-ItemProperty $_.PSPath -Name IsPromoted -Value 1 -Type DWord }
            $pinned = $true
        }
    }
    return $pinned
}
$script:pinTries = 0
$pinTimer = New-Object System.Windows.Forms.Timer
$pinTimer.Interval = 3000
$pinTimer.add_Tick({
    $script:pinTries++
    $ok = $false
    try { $ok = Set-TrayPinned } catch {}
    if ($ok -or $script:pinTries -ge 10) { $pinTimer.Stop() }
})
$pinTimer.Start()
[System.Windows.Forms.Application]::Run()
$tray.Dispose()
$mutex.ReleaseMutex()
