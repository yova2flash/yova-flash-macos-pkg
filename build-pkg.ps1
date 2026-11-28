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

function Invoke-WithRetry([scriptblock]$Action, [int]$Attempts = 5) {
    for ($i = 1; $i -le $Attempts; $i++) {
        Write-Host "  attempt $i/$Attempts"
        $result = & $Action 2>&1
        if ($LASTEXITCODE -eq 0) { return $result }
        Write-Host "  failed: $($result | Select-Object -First 1)" -ForegroundColor Yellow
    }
    throw "Command failed after $Attempts attempts. Check your network and try again."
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
    # Use the REST API instead of `gh repo create`: the CLI uses GraphQL,
    # which can time out on some networks even when REST works.
    $login = (Invoke-WithRetry { gh api user --jq .login }).ToString().Trim()
    $visibility = if ($Private) { "true" } else { "false" }
    Write-Host "Creating repo '$RepoName' under '$login' (private=$visibility)..."

    $existing = gh api "repos/$login/$RepoName" 2>$null
    if ($LASTEXITCODE -ne 0) {
        Invoke-WithRetry {
            gh api -X POST user/repos `
                -F name=$RepoName `
                -F "private=$visibility" `
                -F description="Yova Flash macOS app"
        } | Out-Null
    } else {
        Write-Host "Repo already exists; reusing it."
    }

    Invoke-WithRetry {
        gh api -X PATCH "repos/$login/$RepoName" -F "private=$visibility"
    } | Out-Null

    git remote add origin "https://github.com/$login/$RepoName.git"
    $remote = "https://github.com/$login/$RepoName.git"
}

Write-Host "Remote: $remote"
Invoke-WithRetry { git push -u origin main }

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
