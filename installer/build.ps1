# Gera o instalador dist\StretchToggle-Setup-<versão>.exe com o Inno Setup 6.
#   powershell -ExecutionPolicy Bypass -File installer\build.ps1 [-Version 1.0.0]
# Precisa do Inno Setup:  winget install JRSoftware.InnoSetup
param([string]$Version = '1.0.0')
$ErrorActionPreference = 'Stop'

$iscc = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 não encontrado. Instale com: winget install JRSoftware.InnoSetup' }

& $iscc "/DAppVersion=$Version" (Join-Path $PSScriptRoot 'StretchToggle.iss')
if ($LASTEXITCODE -ne 0) { throw "ISCC falhou (código $LASTEXITCODE)" }
