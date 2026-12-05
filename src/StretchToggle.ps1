# StretchToggle - ícone na bandeja que alterna entre as suas resoluções personalizadas e a resolução padrão do PC.
#   Clique esquerdo: aplica a resolução personalizada principal (a última usada) ou, se já estiver nela,
#                    volta para a padrão.
#   Clique direito:  lista as resoluções personalizadas encontradas; escolher uma aplica e a torna principal.
#   Ao aplicar uma personalizada, os monitores são desativados no Gerenciador de Dispositivos; ao voltar,
#   são reativados.
# Precisa rodar como administrador (desativar dispositivos exige isso).

$ErrorActionPreference = 'Stop'
$AppDir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$StateFile    = Join-Path $AppDir 'disabled-monitors.txt'
$SettingsFile = Join-Path $AppDir 'settings.json'
$LogFile      = Join-Path $AppDir 'StretchToggle.log'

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
$mutex = New-Object System.Threading.Mutex($true, 'Global\StretchToggleTray', [ref]$created)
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
            Disable-Monitors
            Start-Sleep -Milliseconds 1500
            Set-Resolution $r
            $Settings.Principal = $r
            Save-Settings
            Show-Tip "Resolução personalizada: $(Format-Res $r)."
        } catch {
            Write-Log "ERRO ao aplicar $(Format-Res $r): $($_.Exception.Message)"
            Show-Tip "Não deu para aplicar $($r.W)x$($r.H): $($_.Exception.Message)" 'Error'
        }
    }
}

function Exit-Custom {
    Invoke-Guarded {
        try {
            Enable-Monitors
            Start-Sleep -Milliseconds 1500
            if (-not $Settings.Native) { Update-Detection }
            if (-not $Settings.Native) { throw 'resolução padrão desconhecida' }
            Set-Resolution $Settings.Native
            Update-Detection
            Show-Tip "Resolução padrão: $(Format-Res $Settings.Native)."
        } catch {
            Write-Log "ERRO ao voltar ao padrão: $($_.Exception.Message)"
            Show-Tip "Não deu para voltar ao padrão: $($_.Exception.Message)" 'Error'
        }
    }
}

function Switch-Mode {
    if (Test-IsCustom) { Exit-Custom; return }
    $p = Get-Principal
    if ($p) { Enter-Custom $p }
    else { Show-Tip 'Nenhuma resolução personalizada encontrada. Crie uma no painel da sua placa de vídeo e clique em "Atualizar lista".' 'Warning' }
}

# ---------------- Bandeja ----------------
function New-TrayIcon([bool]$custom) {
    # Monitor em linhas (estilo dos ícones da bandeja). Linhas brancas na barra
    # escura, quase pretas na clara. Na personalizada, setas vermelhas de "esticar".
    $light = $false
    try { $light = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).SystemUsesLightTheme -eq 1 } catch {}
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

function Show-Tip([string]$text, [string]$kind = 'Info') {
    $tray.ShowBalloonTip(3000, 'StretchToggle', $text, $kind)
}

function Update-Tray {
    $custom = Test-IsCustom
    $cur = [Display]::Current()
    $tray.Icon = New-TrayIcon $custom
    $text = "StretchToggle: $($cur[0])x$($cur[1]) @ $($cur[2]) Hz" + $(if ($custom) { ' (personalizada)' } else { ' (padrão)' })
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

function Build-Menu {
    $menu.Items.Clear()
    $custom = Test-IsCustom
    $cur = [Display]::Current()
    $principal = Get-Principal

    Add-MenuItem "Atual: $($cur[0])x$($cur[1]) @ $($cur[2]) Hz" $null $null $false
    [void]$menu.Items.Add('-')
    Add-MenuItem 'Resoluções personalizadas (escolha a principal):' $null $null $false
    if (@($Settings.Customs).Count -eq 0) {
        Add-MenuItem '   nenhuma encontrada' $null $null $false
    } else {
        foreach ($r in $Settings.Customs) {
            $isPrincipal = $principal -and $r.W -eq $principal.W -and $r.H -eq $principal.H
            $isCurrent = $cur[0] -eq $r.W -and $cur[1] -eq $r.H
            Add-MenuItem "   $(Format-Res $r)" { param($s, $e) Enter-Custom $s.Tag } $r $true $isCurrent $isPrincipal
        }
    }
    [void]$menu.Items.Add('-')
    Add-MenuItem "Voltar ao padrão do PC ($(Format-Res $Settings.Native))" { Exit-Custom } $null ($custom -and $Settings.Native) (-not $custom)
    [void]$menu.Items.Add('-')
    Add-MenuItem 'Atualizar lista' { Update-Detection; Update-Tray; Show-Tip "Padrão: $(Format-Res $Settings.Native). Personalizadas encontradas: $(@($Settings.Customs).Count)." } $null (-not (Test-Path $StateFile))
    Add-MenuItem 'Abrir log' { if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } }
    Add-MenuItem 'Sair' { $tray.Visible = $false; [System.Windows.Forms.Application]::Exit() }
}

$menu.add_Opening({ Build-Menu })
$tray.add_MouseClick({ param($s, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Switch-Mode } })

$Settings = Read-Settings
Update-Detection
Update-Tray
$tray.Visible = $true
Write-Log 'Iniciado.'
[System.Windows.Forms.Application]::Run()
$tray.Dispose()
$mutex.ReleaseMutex()
