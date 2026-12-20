#!/usr/bin/env pwsh

# Updates Windows' setup, as ./update.sh does on macOS, Linux and WSL: pulls this repo, then
# reruns install.ps1. Run `dotfiles update` in PowerShell 7, or run .\update.ps1.
# It pulls only on main with no uncommitted changes; otherwise it uses the repo as it is.
# Windows has no doctor or admin steps yet, so it takes no options.

# PowerShell reads all of this file before it runs any of it, so the pull can change it.

$ErrorActionPreference = 'Stop'
# A git command that fails sets $LASTEXITCODE, which this checks, even if a profile asks
# PowerShell 7 to stop on it.
$PSNativeCommandUseErrorActionPreference = $false

if ($args.Count -gt 0) {
    $wantsHelp = $args.Count -eq 1 -and ($args[0] -eq '-h' -or $args[0] -eq '--help')
    if (-not $wantsHelp) {
        # Options such as --full are for update.sh. This writes to stderr as update.sh's >&2
        # does: one line, in Windows PowerShell 5.1 too, where Write-Error would add its
        # category and ID, and in a runspace with no host, where $Host.UI would drop it.
        $got = ($args | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
        [Console]::Error.WriteLine("error: update.ps1 doesn't take $got on Windows, so nothing was updated. To update, run it again with no options.")
    }
    Get-Content -LiteralPath $PSCommandPath -TotalCount 6 | Select-Object -Skip 2 | ForEach-Object { $_ -replace '^# ?', '' }
    if ($wantsHelp) {
        exit 0
    }
    exit 2
}

if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') {
    Write-Error 'update.ps1 updates Windows. On macOS, Linux and WSL, run ./update.sh instead.'
    exit 1
}

function Write-Step([string]$Message) {
    Write-Output ''
    Write-Output "==> $Message"
}

# Runs git and reads what it writes as UTF-8. Otherwise PowerShell reads it in the console's
# code page, such as 437, which garbles a curly quote in a commit's subject.
function Get-GitOutput([string[]]$Arguments) {
    $consoleEncoding = [Console]::OutputEncoding
    try {
        # A host without a console, such as the ISE, can't change its encoding.
        try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
        & git @Arguments
    } finally {
        if ([Console]::OutputEncoding -ne $consoleEncoding) {
            [Console]::OutputEncoding = $consoleEncoding
        }
    }
}

$repo = (Resolve-Path -LiteralPath $PSScriptRoot).Path

if (-not (Get-Command git.exe -CommandType Application -ErrorAction Ignore)) {
    Write-Error "git isn't installed, so $repo can't be pulled. Install Git for Windows (winget install --exact --id Git.Git --source winget), then run this again."
}

$branch = git -C $repo symbolic-ref -q --short HEAD
if ($branch -ne 'main') {
    $where = if ($branch) { $branch } else { 'a detached HEAD' }
    Write-Step "Not pulling $repo, since it's on $where"
} else {
    $changes = git -C $repo status --porcelain
    if ($LASTEXITCODE -ne 0) {
        Write-Error "couldn't read the status of $repo. Fix that, then run this again."
    }
    if ($changes) {
        Write-Step "Not pulling $repo, since it has uncommitted changes"
    } else {
        Write-Step "Pulling $repo"
        $before = git -C $repo rev-parse HEAD
        git -C $repo pull --ff-only
        if ($LASTEXITCODE -ne 0) {
            Write-Error "couldn't pull $repo. Fix that, then run this again."
        }
        if ((git -C $repo rev-parse HEAD) -ne $before) {
            Write-Step 'New on main'
            Get-GitOutput -Arguments '-C', $repo, 'log', '--format=  %s', "$before..HEAD"
        }
    }
}

Write-Step 'Running install.ps1'
& (Join-Path $repo 'install.ps1')

Write-Step 'Done. Open a new terminal to use the new setup.'
