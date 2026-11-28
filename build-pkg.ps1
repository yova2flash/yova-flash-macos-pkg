<#
.SYNOPSIS
  One-shot: create GitHub repo, push Yova Flash, build on a macOS runner, download the .pkg.

.EXAMPLE
  .\build-pkg.ps1

.EXAMPLE
  .\build-pkg.ps1 -RepoName my-yova-flash -Private
#>
param(
    [string]$RepoName = "yova-flash",
    [switch]$Private
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

function Write-Step([string]$text) {
    Write-Host ""
    Write-Host "== $text ==" -ForegroundColor Cyan
}

Write-Step "Yova Flash - build macOS .pkg on GitHub Actions"

# ---------------------------------------------------------------- git
Write-Step "Checking git"
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw "git is not installed. Install Git for Windows and re-run."
}
git --version

# ---------------------------------------------------------------- gh
Write-Step "Checking GitHub CLI"
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host "GitHub CLI not found. Installing with winget..."
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "winget not found. Install GitHub CLI from https://cli.github.com and re-run."
    }
    winget install --id GitHub.cli --exact --accept-source-agreements --accept-package-agreements
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$machinePath;$userPath"
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw "GitHub CLI still not found in PATH. Open a NEW terminal and re-run."
}
gh --version

# ---------------------------------------------------------------- auth
Write-Step "Checking GitHub login"
$authOk = $true
try { gh auth status 2>&1 | Out-Null } catch { $authOk = $false }
if (-not $authOk) {
    Write-Host "Opening browser login..."
    gh auth login --web --git-protocol https --scopes repo,workflow
}

# ---------------------------------------------------------------- commit
Write-Step "Preparing local repository"
if (-not (Test-Path -LiteralPath ".git")) {
    git init -b main
}
git add -A
$changes = git status --porcelain
if ($changes) {
    git commit -m "Yova Flash macOS app"
} else {
    Write-Host "No new changes to commit."
}

# ---------------------------------------------------------------- remote
Write-Step "Creating / checking GitHub repository"
$remote = $null
try { $remote = git remote get-url origin 2>$null } catch { $remote = $null }

if (-not $remote) {
    $visibility = if ($Private) { "--private" } else { "--public" }
    Write-Host "Creating $visibility repo '$RepoName'..."
    gh repo create $RepoName $visibility --source=. --remote=origin --push
} else {
    Write-Host "Using existing remote: $remote"
    git push -u origin main
}

# ---------------------------------------------------------------- workflow
Write-Step "Starting macOS build"
gh workflow run build.yml --ref main
Start-Sleep -Seconds 8

$runId = gh run list --workflow build.yml --limit 1 --json databaseId --jq '.[0].databaseId'
if (-not $runId) {
    throw "Could not find a workflow run. Check: gh run list --workflow build.yml"
}
Write-Host "Run ID: $runId"
Write-Host "Live log: https://github.com/$(gh api user --jq .login)/$RepoName/actions/runs/$runId"

gh run watch $runId --exit-status

# ---------------------------------------------------------------- download
Write-Step "Downloading artifact"
if (Test-Path -LiteralPath "artifacts") { Remove-Item -LiteralPath "artifacts" -Recurse -Force }
gh run download $runId --name YovaFlash-macos --dir artifacts

Write-Host ""
Write-Host "DONE." -ForegroundColor Green
Write-Host "Package: $(Join-Path $PWD 'artifacts\YovaFlash.pkg')" -ForegroundColor Green
Write-Host "App:     $(Join-Path $PWD 'artifacts\YovaFlash.app')" -ForegroundColor Green
