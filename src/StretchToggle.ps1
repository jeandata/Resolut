# StretchToggle - ícone na bandeja que alterna entre a resolução esticada e a normal.
#   Modo esticado: desativa os monitores (Gerenciador de Dispositivos) e muda para a resolução personalizada.
#   Modo normal:   reativa os monitores e volta para a resolução nativa.
# Precisa rodar como administrador (desativar dispositivos exige isso).

# ---------------- Configuração ----------------
$Stretched = @{ Width = 1280; Height = 882; Hz = 360 }
$Normal    = @{ Width = 1920; Height = 1080; Hz = 360 }
# ----------------------------------------------

$ErrorActionPreference = 'Stop'
$AppDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$StateFile = Join-Path $AppDir 'disabled-monitors.txt'
$LogFile   = Join-Path $AppDir 'StretchToggle.log'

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

    public static bool HasMode(int w, int h, int hz) {
        var d = New();
        for (int i = 0; EnumDisplaySettings(null, i, ref d); i++)
            if (d.dmPelsWidth == w && d.dmPelsHeight == h && d.dmDisplayFrequency == hz) return true;
        return false;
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

function Set-Resolution($mode) {
    $r = [Display]::Set($mode.Width, $mode.Height, $mode.Hz, $false)
    Write-Log "Resolução $($mode.Width)x$($mode.Height)@$($mode.Hz) -> código $r"
    if ($r -lt 0) { throw "O Windows recusou $($mode.Width)x$($mode.Height) a $($mode.Hz) Hz (código $r)." }
}

function Disable-Monitors {
    $mons = @(Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue | Where-Object Status -eq 'OK')
    if ($mons.Count -eq 0) { Write-Log 'Nenhum monitor ativo para desativar.'; return }
    # Guarda quais foram desativados, para reativar exatamente esses.
    $ids = @($mons.InstanceId)
    $previous = @(if (Test-Path $StateFile) { Get-Content $StateFile })
    ($previous + $ids | Select-Object -Unique) | Set-Content -Path $StateFile -Encoding UTF8
    foreach ($m in $mons) {
        Disable-PnpDevice -InstanceId $m.InstanceId -Confirm:$false
        Write-Log "Monitor desativado: $($m.FriendlyName) [$($m.InstanceId)]"
    }
}

function Enable-Monitors {
    $ids = @(if (Test-Path $StateFile) { Get-Content $StateFile | Where-Object { $_ } })
    # Também pega qualquer monitor presente que esteja desativado (código 22).
    $ids += @(Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue |
              Where-Object { $_.ConfigManagerErrorCode -eq 22 } | ForEach-Object InstanceId)
    foreach ($id in ($ids | Select-Object -Unique)) {
        try {
            Enable-PnpDevice -InstanceId $id -Confirm:$false
            Write-Log "Monitor reativado: [$id]"
        } catch { Write-Log "Falha ao reativar [$id]: $($_.Exception.Message)" }
    }
    Remove-Item $StateFile -ErrorAction SilentlyContinue
}

function Test-IsStretched {
    $c = [Display]::Current()
    return ($c[0] -eq $Stretched.Width -and $c[1] -eq $Stretched.Height)
}

# ---------------- Bandeja ----------------
function New-TrayIcon([bool]$stretched) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $color = if ($stretched) { [System.Drawing.Color]::FromArgb(255, 70, 85) } else { [System.Drawing.Color]::FromArgb(120, 120, 130) }
    $brush = New-Object System.Drawing.SolidBrush $color
    $g.FillRectangle($brush, 2, 6, 28, 20)
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 2
    if ($stretched) {
        $g.DrawLine($pen, 6, 16, 26, 16); $g.DrawLine($pen, 6, 16, 10, 12); $g.DrawLine($pen, 6, 16, 10, 20)
        $g.DrawLine($pen, 26, 16, 22, 12); $g.DrawLine($pen, 26, 16, 22, 20)
    } else {
        $g.DrawRectangle($pen, 9, 10, 14, 12)
    }
    $g.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

$tray = New-Object System.Windows.Forms.NotifyIcon
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemStretch = $menu.Items.Add("Ativar modo esticado ($($Stretched.Width)x$($Stretched.Height))")
$itemNormal  = $menu.Items.Add("Voltar ao normal ($($Normal.Width)x$($Normal.Height))")
[void]$menu.Items.Add('-')
$itemLog  = $menu.Items.Add('Abrir log')
$itemExit = $menu.Items.Add('Sair')
$tray.ContextMenuStrip = $menu

function Update-Tray {
    $s = Test-IsStretched
    $tray.Icon = New-TrayIcon $s
    $tray.Text = if ($s) { "StretchToggle: esticado ($($Stretched.Width)x$($Stretched.Height))" } else { "StretchToggle: normal ($($Normal.Width)x$($Normal.Height))" }
    $itemStretch.Enabled = -not $s
    $itemNormal.Enabled  = $s
    $itemStretch.Font = New-Object System.Drawing.Font($menu.Font, $(if (-not $s) { 'Bold' } else { 'Regular' }))
    $itemNormal.Font  = New-Object System.Drawing.Font($menu.Font, $(if ($s) { 'Bold' } else { 'Regular' }))
}

function Show-Tip([string]$text, [string]$kind = 'Info') {
    $tray.ShowBalloonTip(3000, 'StretchToggle', $text, $kind)
}

function Enter-Stretched {
    try {
        Disable-Monitors
        Start-Sleep -Milliseconds 1500
        Set-Resolution $Stretched
        Show-Tip "Modo esticado: $($Stretched.Width)x$($Stretched.Height) a $($Stretched.Hz) Hz."
    } catch {
        Write-Log "ERRO ao esticar: $($_.Exception.Message)"
        Show-Tip "Não deu para esticar: $($_.Exception.Message)" 'Error'
    }
    Update-Tray
}

function Exit-Stretched {
    try {
        Enable-Monitors
        Start-Sleep -Milliseconds 1500
        Set-Resolution $Normal
        Show-Tip "Voltou ao normal: $($Normal.Width)x$($Normal.Height) a $($Normal.Hz) Hz."
    } catch {
        Write-Log "ERRO ao voltar ao normal: $($_.Exception.Message)"
        Show-Tip "Não deu para voltar ao normal: $($_.Exception.Message)" 'Error'
    }
    Update-Tray
}

$itemStretch.add_Click({ Enter-Stretched })
$itemNormal.add_Click({ Exit-Stretched })
$itemLog.add_Click({ if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } })
$itemExit.add_Click({ $tray.Visible = $false; [System.Windows.Forms.Application]::Exit() })
# Duplo clique alterna.
$tray.add_MouseDoubleClick({ if (Test-IsStretched) { Exit-Stretched } else { Enter-Stretched } })

Update-Tray
$tray.Visible = $true
Write-Log 'Iniciado.'
[System.Windows.Forms.Application]::Run()
$tray.Dispose()
$mutex.ReleaseMutex()
