#!/usr/bin/env pwsh

# Sets up ~/.config/dotfiles/env.local on Windows, as env/install.sh does on macOS, Linux and
# WSL: environment variables for this machine only, and values that shouldn't be public, which
# the PowerShell profile reads after env/env.sh. Runs in PowerShell 7 and in Windows PowerShell
# 5.1. -HomePath is for tests.

param([string]$HomePath = $HOME)

$ErrorActionPreference = 'Stop'

$dotfilesPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$envLocalPath = Join-Path $HomePath '.config\dotfiles\env.local'
$created = $false
if (-not (Test-Path -LiteralPath $envLocalPath)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $envLocalPath) | Out-Null
    $template = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'env.local.template'))
    [System.IO.File]::WriteAllText($envLocalPath, $template, (New-Object System.Text.UTF8Encoding $false))
    Write-Output "Created $envLocalPath for this machine's environment variables. Set any this machine needs there"
    $created = $true
}

# The file in the encoding it has, since an editor or Windows PowerShell 5.1 may have saved it
# as UTF-16 or with a byte order mark. What's added to it keeps that encoding and its line
# endings.
$reader = New-Object System.IO.StreamReader($envLocalPath, (New-Object System.Text.UTF8Encoding $false), $true)
try {
    $text = $reader.ReadToEnd()
    $encoding = $reader.CurrentEncoding
} finally {
    $reader.Dispose()
}
$newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

# Earlier versions set the Go module proxy settings on every machine, in env/env.sh. They're
# internal, so this public repo no longer has them, and each machine keeps its own in
# env.local. These match the values those versions set, without naming them.
$shapes = [ordered]@{
    GOPROXY   = '^https://[A-Za-z0-9.:_/-]+/mod,https://proxy\.golang\.org/,direct\z'
    GONOSUMDB = '^github\.com/[A-Za-z0-9_.-]+/\*\z'
}
$goHeading = @(
    '# Go module proxy settings, which env/env.sh used to set on every machine. Set them if this'
    '# machine uses a private Go module proxy, and comment them out to turn them off. If you'
    '# delete them, the installer adds them back.'
)

# The values the earlier env/env.sh gave the Go settings, from this clone's history, by name.
# Without git, in a shallow clone, or in one whose history was rewritten, there are none.
function Get-OldEnvShValues {
    $values = @{}
    $git = Get-Command git -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $git -or -not (Test-Path -LiteralPath (Join-Path $dotfilesPath '.git'))) {
        return $values
    }
    # A git that fails only leaves the values out, even if a profile asks PowerShell 7 to stop
    # on a native command's exit code. The variables but the last two would read another repo.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $gitVariables = @{}
    foreach ($name in 'GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY', 'GIT_TERMINAL_PROMPT', 'GCM_INTERACTIVE') {
        $gitVariables[$name] = [Environment]::GetEnvironmentVariable($name)
        Remove-Item -LiteralPath "Env:$name" -ErrorAction Ignore
    }
    try {
        $env:GIT_TERMINAL_PROMPT = '0'
        $env:GCM_INTERACTIVE = 'never'
        $lines = & $git.Source -C $dotfilesPath log --format= --patch --no-color --no-ext-diff --no-textconv -G '^export (GOPROXY|GONOSUMDB)=' -- env/env.sh 2> $null
        if ($LASTEXITCODE -eq 0) {
            # The newest commits come first, so a name's first removed line has its last value
            foreach ($line in $lines) {
                if ($line -cmatch '^-export (GOPROXY|GONOSUMDB)=(.*)$' -and -not $values.ContainsKey($Matches[1])) {
                    $values[$Matches[1]] = $Matches[2] -replace "^'(.*)'$", '$1'
                }
            }
        }
    } catch {
        # A git that can't start
    } finally {
        # Not SetEnvironmentVariable, which PowerShell would pass "" to for $null
        foreach ($name in $gitVariables.Keys) {
            if ($null -eq $gitVariables[$name]) {
                Remove-Item -LiteralPath "Env:$name" -ErrorAction Ignore
            } else {
                Set-Item -LiteralPath "Env:$name" -Value $gitVariables[$name]
            }
        }
    }
    return $values
}

# Once per machine, for each Go setting that env.local doesn't name yet, set or commented out,
# keep the value earlier versions set, as env/install.sh does: from this session, if its
# profile read the earlier env/env.sh, as update.ps1's does, or else, on a machine set up
# before, from this clone's history. A session whose profile set DOTFILESPATH is on such a
# machine. Without either, list the name, commented out. From then on, env.local is this
# machine's choice, so a line you comment out stays that way.
$setUpBefore = (-not $created) -or [bool]$env:DOTFILESPATH
$oldValues = $null
$goLines = @()
$goMissing = @()
foreach ($name in $shapes.Keys) {
    if ($text -cmatch "(?m)^[ \t]*(#[ \t]*)?export[ \t]+$name=") {
        continue
    }
    $value = [Environment]::GetEnvironmentVariable($name)
    if (-not ($value -and $value -cmatch $shapes[$name])) {
        $value = $null
        if ($setUpBefore) {
            if ($null -eq $oldValues) {
                $oldValues = Get-OldEnvShValues
            }
            if ($oldValues[$name] -and $oldValues[$name] -cmatch $shapes[$name]) {
                $value = $oldValues[$name]
            }
        }
    }
    if ($value) {
        $goLines += "export $name='$value'"
        Write-Output "Saved $name, which env/env.sh used to set, to $envLocalPath. Comment it out there if this machine doesn't need it"
    } else {
        $goLines += "# export $name="
        $goMissing += $name
    }
}
if ($goLines.Count -gt 0) {
    $block = @()
    if (($text -split '\r?\n') -cnotcontains $goHeading[0]) {
        $block += @('') + $goHeading
    }
    $block += $goLines
    $start = if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $newline } else { '' }
    try {
        [System.IO.File]::AppendAllText($envLocalPath, $start + ($block -join $newline) + $newline, $encoding)
    } catch {
        Write-Warning "Couldn't add the Go module proxy settings that env/env.sh used to set to $envLocalPath, so this machine doesn't have them: $($_.Exception.Message)"
        return
    }
    if ($goMissing.Count -gt 0 -and $setUpBefore) {
        Write-Warning "env/env.sh no longer sets $($goMissing -join ' '), which earlier versions set on every machine, and neither this session nor this clone's history has them. If this machine needs them, copy them from another machine's ~/.config/dotfiles/env.local to $envLocalPath"
    }
}
