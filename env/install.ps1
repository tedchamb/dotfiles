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

# Earlier versions set the Go module proxy settings on every machine, in env/env.sh. They're
# internal, so this public repo no longer has them, and each machine keeps its own in
# env.local. The installer does that once per machine, then leaves them to you, while this
# file is there.
$goSettingsMarker = Join-Path $HomePath '.config\dotfiles\go-settings-moved'
if (Test-Path -LiteralPath $goSettingsMarker) {
    return
}

# The file in the encoding it has, since an editor or Windows PowerShell 5.1 may have saved it
# as UTF-16 or with a byte order mark. What's added to it keeps that encoding and its line
# endings.
try {
    $reader = New-Object System.IO.StreamReader($envLocalPath, (New-Object System.Text.UTF8Encoding $false), $true)
    try {
        $text = $reader.ReadToEnd()
        $encoding = $reader.CurrentEncoding
    } finally {
        $reader.Dispose()
    }
} catch {
    Write-Warning "Couldn't read $envLocalPath, so it doesn't have the Go module proxy settings that env/env.sh used to set, and new sessions may not get them: $($_.Exception.GetBaseException().Message.TrimEnd('.')). Make it readable and writable by you, then run: dotfiles update"
    return
}
$newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

# These match the values earlier versions set, without naming them.
$shapes = [ordered]@{
    GOPROXY   = '^https://[A-Za-z0-9.:_/-]+/mod,https://proxy\.golang\.org/,direct\z'
    GONOSUMDB = '^github\.com/[A-Za-z0-9_.-]+/\*\z'
}
$goHeading = @(
    '# Go module proxy settings, which env/env.sh used to set on every machine. Set them if this'
    "# machine uses a private Go module proxy; comment them out or delete them if it doesn't."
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

# A machine set up before has a session whose profile set DOTFILESPATH, or a PowerShell 7
# profile with the line that loads the shared profile, which install.ps1 adds after this, or
# with the shared profile's own text: a link to it, or a copy, even an old one. As in
# pwsh/install.ps1, that's a profile that defines any of the shared profile's functions as it
# does, which every version of it but the first did.
$setUpBefore = [bool]$env:DOTFILESPATH
$documents = [Environment]::GetFolderPath('MyDocuments')
if (-not $setUpBefore -and $documents -and [System.Environment]::OSVersion.Platform -eq 'Win32NT') {
    $sharedProfile = Join-Path $dotfilesPath 'pwsh\Microsoft.PowerShell_profile.ps1'
    $loadLine = ". '" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($sharedProfile) + "'"
    $pwsh7Profile = Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1'
    try {
        # Not Get-Content, which reads UTF-8 as the ANSI code page in Windows PowerShell 5.1
        $profileText = [System.IO.File]::ReadAllText($pwsh7Profile)
        $functionPattern = '(?im)^[ \t]*function[ \t]+global:([\w-]+)'
        $sharedFunctions = @([regex]::Matches([System.IO.File]::ReadAllText($sharedProfile), $functionPattern) | ForEach-Object { $_.Groups[1].Value })
        $setUpBefore = ($profileText -split '\r?\n') -contains $loadLine -or
            @([regex]::Matches($profileText, $functionPattern) | Where-Object { $sharedFunctions -contains $_.Groups[1].Value }).Count -gt 0
    } catch {
        # There's no profile, or it can't be read
    }
}

# Once per machine, for each Go setting that env.local doesn't name yet, keep the value earlier
# versions set, as env/install.sh does: from this session, if its profile read the earlier
# env/env.sh, as update.ps1's does, or else, on a machine set up before, from this clone's
# history. A machine whose session has a value of another shape, or neither, gets the name
# commented out, which doesn't count as naming it the next time. After that, env.local is this
# machine's to change.
$oldValues = $null
$goLines = @()
$goSaved = @()
$goMissing = @()
foreach ($name in $shapes.Keys) {
    # A line that names it anywhere else, such as an export, set or commented out, is this
    # machine's choice
    $listed = "(?m)^# export $name=[ \t]*\r?$"
    if (($text -creplace $listed) -cmatch "(^|[^A-Za-z0-9_])$name([^A-Za-z0-9_]|$)") {
        continue
    }
    $value = [Environment]::GetEnvironmentVariable($name)
    $ownValue = $false
    if ($value -and $value -cnotmatch $shapes[$name]) {
        # This machine sets its own, somewhere else, so it doesn't get the earlier one
        $value = $null
        $ownValue = $true
    } elseif (-not $value) {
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
        $goSaved += $name
    } else {
        if ($text -cnotmatch $listed) {
            $goLines += "# export $name="
        }
        if (-not $ownValue) {
            $goMissing += $name
        }
    }
}
try {
    if ($goLines.Count -gt 0) {
        $block = @()
        if (($text -split '\r?\n') -cnotcontains $goHeading[0]) {
            $block += @('') + $goHeading
        }
        $block += $goLines
        $start = if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $newline } else { '' }
        [System.IO.File]::AppendAllText($envLocalPath, $start + ($block -join $newline) + $newline, $encoding)
    }
} catch {
    Write-Warning "Couldn't change $envLocalPath, so it doesn't have the Go module proxy settings that env/env.sh used to set, and new sessions may not get them: $($_.Exception.GetBaseException().Message.TrimEnd('.')). Make it writable by you, then run: dotfiles update"
    return
}
if ($goSaved.Count -gt 0) {
    Write-Output "Saved $($goSaved -join ' and '), which env/env.sh used to set, to $envLocalPath. Comment them out or delete them there if this machine doesn't need them"
}
if ($goMissing.Count -gt 0 -and $setUpBefore) {
    Write-Warning "env/env.sh no longer sets $($goMissing -join ' and '), which earlier versions set on every machine, and neither this session nor this clone's history has them. If this machine needs them, copy them from another machine's ~/.config/dotfiles/env.local to $envLocalPath"
}
$marker = @(
    "# The dotfiles installer kept this machine's Go module proxy settings, which env/env.sh used"
    '# to set on every machine, in env.local, or listed their names there. It does that once, so'
    '# it leaves them alone while this file is here. Delete this file to have it look again for'
    '# the ones that env.local has no value for. It keeps any that you set or commented out there.'
)
try {
    [System.IO.File]::WriteAllText($goSettingsMarker, ($marker -join "`n") + "`n", (New-Object System.Text.UTF8Encoding $false))
} catch {
    Write-Warning "Couldn't write $goSettingsMarker, which records that this machine's Go module proxy settings are in env.local, so every update looks for them again, and adds back ones you delete there: $($_.Exception.GetBaseException().Message.TrimEnd('.')). To turn one off, comment out its line instead. To fix this, make that file and its folder writable by you, then run: dotfiles update"
}
