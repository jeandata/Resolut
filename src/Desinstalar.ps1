# Remove o Resolut: reativa monitores desativados, volta a resolução, apaga a tarefa e a pasta.
param(
    [string]$AppData = $env:LOCALAPPDATA,   # só para limpar instalações antigas
    [switch]$Silent,     # usado pelo desinstalador do Windows: sem pausa no final
    [switch]$KeepFiles   # o desinstalador do Windows apaga a pasta sozinho
)
$ErrorActionPreference = 'Continue'
# Roda como administrador: só carrega módulos do PowerShell das pastas do sistema
# (a pasta Documentos do usuário viria primeiro e poderia ter um módulo falso).
$env:PSModulePath = "$env:ProgramFiles\WindowsPowerShell\Modules;$env:SystemRoot\System32\WindowsPowerShell\v1.0\Modules"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-AppData', "`"$AppData`"")
    exit
}

Stop-ScheduledTask -TaskName 'Resolut' -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*Resolut.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# Reativa qualquer monitor desativado.
Get-PnpDevice -Class Monitor -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.ConfigManagerErrorCode -eq 22 } |
    ForEach-Object { Enable-PnpDevice -InstanceId $_.InstanceId -Confirm:$false }

Unregister-ScheduledTask -TaskName 'Resolut' -Confirm:$false -ErrorAction SilentlyContinue
Set-Location $env:TEMP
if (-not $KeepFiles) {
    Remove-Item (Join-Path $env:ProgramFiles 'Resolut') -Recurse -Force -ErrorAction SilentlyContinue
}
# Sobras de instalações antigas, que ficavam na pasta do usuário.
Remove-Item (Join-Path $AppData 'Resolut') -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'Resolut removido. Se a resolucao nao voltou sozinha, ajuste em Configuracoes > Tela.' -ForegroundColor Green
if (-not $Silent) { Start-Sleep -Seconds 6 }
