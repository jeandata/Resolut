# Instala o StretchToggle: copia para %LOCALAPPDATA%\StretchToggle e cria uma tarefa
# que o inicia (como administrador, sem pedir confirmação) sempre que você entrar no Windows.
param(
    [string]$User    = "$env:USERDOMAIN\$env:USERNAME",
    [string]$AppData = $env:LOCALAPPDATA,
    [switch]$Silent   # usado pelo instalador .exe: sem pausa no final
)
$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    # Abre de novo pedindo administrador (o Windows mostra o aviso do UAC).
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"",
        '-User', "`"$User`"", '-AppData', "`"$AppData`"")
    exit
}

try {
    $dest = Join-Path $AppData 'StretchToggle'
    New-Item -ItemType Directory -Force $dest | Out-Null
    # Pelo .exe os arquivos já estão na pasta de destino; pelo script, copia de src\.
    if ((Resolve-Path $PSScriptRoot).Path.TrimEnd('\') -ne (Resolve-Path $dest).Path.TrimEnd('\')) {
        Copy-Item (Join-Path $PSScriptRoot 'StretchToggle.ps1') $dest -Force
        Copy-Item (Join-Path $PSScriptRoot 'Desinstalar.ps1') $dest -Force
    }

    # Atualização: fecha a versão que estiver rodando para iniciar a nova.
    Stop-ScheduledTask -TaskName 'StretchToggle' -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.CommandLine -like '*StretchToggle.ps1*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

    $script = Join-Path $dest 'StretchToggle.ps1'
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File `"$script`""
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $User
    $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName 'StretchToggle' -Action $action -Trigger $trigger -Principal $principal `
        -Settings $settings -Description 'Icone na bandeja para alternar a resolucao esticada.' -Force | Out-Null

    Start-ScheduledTask -TaskName 'StretchToggle'
    Write-Host "StretchToggle instalado em $dest e iniciado. Procure o icone na bandeja." -ForegroundColor Green
} catch {
    Write-Host "Falhou: $($_.Exception.Message)" -ForegroundColor Red
    if ($Silent) { exit 1 }
}
if (-not $Silent) { Start-Sleep -Seconds 6 }
