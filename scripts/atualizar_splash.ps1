# Atualiza o splash nativo (Android e iOS) a partir de assets/images/splash_screen.png
# Use: coloque sua imagem em assets/images/splash_screen.png (ex.: 1080x1920 px) e execute:
#   .\scripts\atualizar_splash.ps1
# Nota: nao usamos drawable-nodpi para evitar erro AAPT2 no build.

$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root "assets\images\splash_screen.png"

if (-not (Test-Path $src)) {
    Write-Host "ERRO: Coloque a imagem do splash em: assets\images\splash_screen.png"
    exit 1
}

$androidDrawable = Join-Path $root "android\app\src\main\res\drawable\splash_screen.png"
$iosLaunch = Join-Path $root "ios\Runner\Assets.xcassets\LaunchImage.imageset\LaunchImage.png"

Copy-Item $src -Destination $androidDrawable -Force
Copy-Item $src -Destination $iosLaunch -Force

Write-Host "Splash atualizado (Android drawable + iOS LaunchImage). Rode flutter clean e flutter run para ver a mudanca."
