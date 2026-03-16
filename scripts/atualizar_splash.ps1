# Atualiza o splash nativo (Android e iOS) a partir de assets/images/splash_screen.png
# Use: coloque sua imagem em assets/images/splash_screen.png (1080x1920 ou 1242x2688 px) e execute:
#   .\scripts\atualizar_splash.ps1

$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root "assets\images\splash_screen.png"

if (-not (Test-Path $src)) {
    Write-Host "ERRO: Coloque a imagem do splash em: assets\images\splash_screen.png"
    exit 1
}

$androidDrawable = Join-Path $root "android\app\src\main\res\drawable\splash_screen.png"
$androidNodpi = Join-Path $root "android\app\src\main\res\drawable-nodpi\splash_screen.png"
$iosLaunch = Join-Path $root "ios\Runner\Assets.xcassets\LaunchImage.imageset\LaunchImage.png"

Copy-Item $src -Destination $androidDrawable -Force
Copy-Item $src -Destination $androidNodpi -Force
Copy-Item $src -Destination $iosLaunch -Force

Write-Host "Splash atualizado. Faça um flutter clean e flutter run para ver a mudança."
