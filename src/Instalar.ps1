# Instala o StretchToggle: copia para %LOCALAPPDATA%\StretchToggle e cria uma tarefa
# que o inicia (como administrador, sem pedir confirmação) sempre que você entrar no Windows.
param(
    [string]$User    = "$env:USERDOMAIN\$env:USERNAME",
    [string]$AppData = $env:LOCALAPPDATA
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
    Copy-Item (Join-Path $PSScriptRoot 'StretchToggle.ps1') $dest -Force
    Copy-Item (Join-Path $PSScriptRoot 'Desinstalar.ps1') $dest -Force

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
}
Start-Sleep -Seconds 6
