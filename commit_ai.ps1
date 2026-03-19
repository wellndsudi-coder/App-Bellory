# Simple “AI commit helper”
# Usage:
#   .\commit_ai.ps1
#   .\commit_ai.ps1 -Message "Seu comentário"
# Optional:
#   .\commit_ai.ps1 -Message "Seu comentário" -Push

param(
  [Parameter(Mandatory=$false)]
  [string]$Message,

  [Parameter(Mandatory=$false)]
  [switch]$Push
)

$ErrorActionPreference = "Stop"

Set-Location (Split-Path -Parent $MyInvocation.MyCommand.Path)

if ([string]::IsNullOrWhiteSpace($Message)) {
  $Message = Read-Host "Comentário do commit"
}

if ([string]::IsNullOrWhiteSpace($Message)) {
  Write-Host "Nenhuma mensagem informada. Abortando."
  exit 1
}

Write-Host "Staging all changes (git add -A)..."
git add -A

Write-Host "Checking if there is anything to commit..."
git diff --cached --quiet
if ($LASTEXITCODE -eq 0) {
  Write-Host "Nada para commitar."
  exit 0
}

Write-Host "Creating commit..."
git commit -m $Message

if ($Push) {
  Write-Host "Pushing to remote..."
  git push
}

