# Remove o StretchToggle: reativa monitores desativados, volta a resolução, apaga a tarefa e a pasta.
param([string]$AppData = $env:LOCALAPPDATA)
$ErrorActionPreference = 'Continue'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-AppData', "`"$AppData`"")
    exit
}

Stop-ScheduledTask -TaskName 'StretchToggle' -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*StretchToggle.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# Reativa qualquer monitor desativado.
Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.ConfigManagerErrorCode -eq 22 } |
    ForEach-Object { Enable-PnpDevice -InstanceId $_.InstanceId -Confirm:$false }

Unregister-ScheduledTask -TaskName 'StretchToggle' -Confirm:$false -ErrorAction SilentlyContinue
$dir = Join-Path $AppData 'StretchToggle'
Set-Location $env:TEMP
Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'StretchToggle removido. Se a resolucao nao voltou sozinha, ajuste em Configuracoes > Tela.' -ForegroundColor Green
Start-Sleep -Seconds 6
