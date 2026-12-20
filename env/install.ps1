#!/usr/bin/env pwsh

# Sets up ~/.config/dotfiles/env.local on Windows, as env/install.sh does on macOS, Linux and
# WSL: environment variables for this machine only, and values that shouldn't be public, which
# the PowerShell profile reads after env/env.sh. Runs in PowerShell 7 and in Windows PowerShell
# 5.1. -HomePath is for tests.

param([string]$HomePath = $HOME)

$ErrorActionPreference = 'Stop'

$envLocalPath = Join-Path $HomePath '.config\dotfiles\env.local'
$utf8 = New-Object System.Text.UTF8Encoding $false
$created = $false
if (-not (Test-Path -LiteralPath $envLocalPath)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $envLocalPath) | Out-Null
    $template = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'env.local.template'))
    [System.IO.File]::WriteAllText($envLocalPath, $template, $utf8)
    Write-Output "Created $envLocalPath for this machine's environment variables, such as a private Go module proxy. Edit it to set them"
    $created = $true
}

# Once per machine, for each Go setting that env.local doesn't name yet, set or commented out,
# as env/install.sh does: keep the value earlier versions set, which this session still has
# if its profile read the earlier env/env.sh, as update.ps1's does, or else list the name. From
# then on, env.local is this machine's choice, so a line you comment out stays that way. The
# patterns match the values those versions set, without naming them.
$shapes = [ordered]@{
    GOPROXY   = '^https://[A-Za-z0-9.:_/-]+/mod,https://proxy\.golang\.org/,direct$'
    GONOSUMDB = '^github\.com/[A-Za-z0-9_.-]+/\*$'
}
$text = [System.IO.File]::ReadAllText($envLocalPath)
$goLines = @()
$goMissing = @()
foreach ($name in $shapes.Keys) {
    if ($text -cmatch "(?m)^[ \t]*(#[ \t]*)?export[ \t]+$name=") {
        continue
    }
    $value = [System.Environment]::GetEnvironmentVariable($name)
    if ($value -and $value -cmatch $shapes[$name]) {
        $goLines += "export $name='$value'"
        Write-Output "Saved $name from this session to $envLocalPath, since env/env.sh no longer sets it. Comment it out there if this machine doesn't need it"
    } else {
        $goLines += "# export $name="
        $goMissing += $name
    }
}
if ($goLines.Count -gt 0) {
    $block = @('', '# Go module proxy settings. To turn them off, comment them out; if you delete them, the installer adds them back.') + $goLines
    $newline = if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { "`n" } else { '' }
    [System.IO.File]::AppendAllText($envLocalPath, $newline + ($block -join "`n") + "`n", $utf8)
    if ($goMissing.Count -gt 0 -and -not $created) {
        Write-Warning "env/env.sh no longer sets $($goMissing -join ' '), which earlier versions set on every machine. If this machine needs them, set them in $envLocalPath"
    }
}
