# Gera o instalador dist\StretchToggle-Setup-<versão>.exe com o Inno Setup 6.
#   powershell -ExecutionPolicy Bypass -File installer\build.ps1
# A versão vem de $AppVersion em src\StretchToggle.ps1 (o app usa o mesmo número para
# saber se há atualização). Precisa do Inno Setup:  winget install JRSoftware.InnoSetup
$ErrorActionPreference = 'Stop'

$src = Join-Path $PSScriptRoot '..\src\StretchToggle.ps1'
$m = Select-String -Path $src -Pattern "^\`$AppVersion\s*=\s*'([0-9.]+)'" | Select-Object -First 1
if (-not $m) { throw "Não achei `$AppVersion em $src" }
$Version = $m.Matches[0].Groups[1].Value
Write-Host "Versão: $Version"

$iscc = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 não encontrado. Instale com: winget install JRSoftware.InnoSetup' }

& $iscc "/DAppVersion=$Version" (Join-Path $PSScriptRoot 'StretchToggle.iss')
if ($LASTEXITCODE -ne 0) { throw "ISCC falhou (código $LASTEXITCODE)" }
