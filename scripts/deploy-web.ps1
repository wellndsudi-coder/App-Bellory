# Build e deploy da web no Firebase Hosting (Bellory).
# Uso: .\scripts\deploy-web.ps1

Set-Location $PSScriptRoot\..

Write-Host "Building Flutter web..." -ForegroundColor Cyan
flutter build web --base-href "/"

if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed." -ForegroundColor Red
    exit 1
}

Write-Host "Deploying to Firebase Hosting..." -ForegroundColor Cyan
firebase deploy --only hosting

if ($LASTEXITCODE -ne 0) {
    Write-Host "Deploy failed." -ForegroundColor Red
    exit 1
}

Write-Host "Done. Open your hosting URL (e.g. https://bellory-a9b94.web.app)" -ForegroundColor Green
