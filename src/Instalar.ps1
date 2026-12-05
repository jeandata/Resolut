# Instala o Resolut em "Arquivos de Programas\Resolut" e cria uma tarefa que o inicia
# (como administrador, sem pedir confirmação) sempre que você entrar no Windows.
# A pasta fica em Arquivos de Programas porque só administrador consegue alterá-la: como a
# tarefa roda o script como administrador, ele não pode ficar numa pasta que o usuário altera.
param(
    [string]$User    = "$env:USERDOMAIN\$env:USERNAME",
    [string]$AppData = $env:LOCALAPPDATA,   # só para migrar instalações antigas
    [switch]$Silent   # usado pelo instalador .exe: sem pausa no final
)
$ErrorActionPreference = 'Stop'
# Roda como administrador: só carrega módulos do PowerShell das pastas do sistema
# (a pasta Documentos do usuário viria primeiro e poderia ter um módulo falso).
$env:PSModulePath = "$env:ProgramFiles\WindowsPowerShell\Modules;$env:SystemRoot\System32\WindowsPowerShell\v1.0\Modules"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    # Abre de novo pedindo administrador (o Windows mostra o aviso do UAC).
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"",
        '-User', "`"$User`"", '-AppData', "`"$AppData`"")
    exit
}

function Stop-App([string]$name) {
    Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.CommandLine -like "*$name.ps1*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

try {
    $dest = Join-Path $env:ProgramFiles 'Resolut'
    New-Item -ItemType Directory -Force $dest | Out-Null

    # Fecha a versão que estiver rodando (atualização) e as de nomes/pastas antigos.
    Stop-App 'Resolut'
    Stop-App 'StretchToggle'

    # Pelo .exe os arquivos já estão na pasta de destino; pelo script, copia de src\.
    if ((Resolve-Path $PSScriptRoot).Path.TrimEnd('\') -ne (Resolve-Path $dest).Path.TrimEnd('\')) {
        Copy-Item (Join-Path $PSScriptRoot 'Resolut.ps1') $dest -Force
        Copy-Item (Join-Path $PSScriptRoot 'Desinstalar.ps1') $dest -Force
    }

    # Migração de instalações antigas, que ficavam na pasta do usuário:
    # traz as configurações e apaga o resto.
    Unregister-ScheduledTask -TaskName 'StretchToggle' -Confirm:$false -ErrorAction SilentlyContinue
    foreach ($old in (Join-Path $AppData 'Resolut'), (Join-Path $AppData 'StretchToggle')) {
        if (-not (Test-Path $old)) { continue }
        foreach ($f in 'settings.json', 'disabled-monitors.txt', 'last-update-check.txt') {
            $from = Join-Path $old $f
            if ((Test-Path $from) -and -not (Test-Path (Join-Path $dest $f))) { Copy-Item $from $dest }
        }
        Remove-Item $old -Recurse -Force -ErrorAction SilentlyContinue
    }

    $script = Join-Path $dest 'Resolut.ps1'
    $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File `"$script`""
    $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $User
    $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName 'Resolut' -Action $action -Trigger $trigger -Principal $principal `
        -Settings $settings -Description 'Resolut: alterna entre a resolucao oficial e a estendida.' -Force | Out-Null

    Start-ScheduledTask -TaskName 'Resolut'
    Write-Host "Resolut instalado em $dest e iniciado. Procure o icone na bandeja." -ForegroundColor Green
} catch {
    Write-Host "Falhou: $($_.Exception.Message)" -ForegroundColor Red
    if ($Silent) { exit 1 }
}
if (-not $Silent) { Start-Sleep -Seconds 6 }
