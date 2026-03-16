# Gera o AAB de release assinado (requer android/key.properties e keystore configurados).
# Uso: .\scripts\build-release-aab.ps1
# Ver docs/RELEASE_SIGNING.md para criar o keystore e key.properties.

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = ".." }
Set-Location $root

Write-Host "Gerando AAB de release..." -ForegroundColor Cyan
flutter build appbundle
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$aab = Join-Path $root "build\app\outputs\bundle\release\app-release.aab"
if (Test-Path $aab) {
    Write-Host "AAB gerado: $aab" -ForegroundColor Green
} else {
    Write-Host "Aviso: arquivo AAB nao encontrado em $aab" -ForegroundColor Yellow
}
