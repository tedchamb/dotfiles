#!/usr/bin/env pwsh

# Loads the shared PowerShell profile, pwsh/Microsoft.PowerShell_profile.ps1, in PowerShell 7
# on Windows. pwsh/install.sh links the profile on macOS and Linux; on Windows, making a link
# needs Developer Mode or admin rights. So this adds a line at the top of PowerShell's own
# profile that runs the shared one, and keeps the rest of the file for settings for this
# machine. A profile that's only a copy of the shared one, which would go stale, gets the line
# in place of the copy, which it keeps in a backup. Runs in PowerShell 7 and in Windows
# PowerShell 5.1, and installs PowerShell 7 with winget when it's missing. Windows PowerShell
# 5.1 has its own profile, which this leaves alone.

$ErrorActionPreference = 'Stop'

$dotfilesPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $dotfilesPath 'lib\winget.ps1')
$sharedProfile = Join-Path $dotfilesPath 'pwsh\Microsoft.PowerShell_profile.ps1'
# The shared profile's functions, as every version of it but the first defines them
$functionPattern = '(?im)^\s*function\s+global:([\w-]+)'

# Text to compare profiles by: with LF line endings, and without spaces at the ends of lines
# or blank lines at the start and end, so a copy that an editor saved differently matches.
function ConvertTo-ComparableText([string]$Text) {
    ($Text -replace '[ \t\r]+(?=\n|$)').Trim("`n")
}

# Whether two paths are one file, through a link on either side: a symbolic link, a junction
# to one of its folders, or a hard link. Windows won't open a file for writing while another
# handle to it shares only reading. A file this can't open for writing counts as one too, so
# that it's left alone.
function Test-SameFile([string]$Path, [string]$OtherPath) {
    try {
        $held = [System.IO.File]::Open($OtherPath, 'Open', 'Read', 'Read')
        try {
            [System.IO.File]::Open($Path, 'Open', 'Write', 'ReadWrite').Dispose()
        } finally {
            $held.Dispose()
        }
        return $false
    } catch {
        return $true
    }
}

# Every version of the shared profile in the repo's history, as ConvertTo-ComparableText gives
# it. None without git, or without the history, as in a download of the repo.
function Get-SharedProfileHistory {
    $git = Get-Command git.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $git) {
        return
    }
    # A git that fails, such as in a repo that another user owns, only leaves the history out,
    # even if a profile asks PowerShell 7 to stop on a native command's exit code.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $consoleEncoding = [Console]::OutputEncoding
    # GIT_DIFF_OPTS would override --unified
    $diffOptions = $env:GIT_DIFF_OPTS
    try {
        Remove-Item -LiteralPath Env:GIT_DIFF_OPTS -ErrorAction Ignore
        # As in update.ps1, read git's output as UTF-8, not in the console's code page. A host
        # without a console, such as the ISE, can't change its encoding.
        try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
        $diff = & $git.Source -C $dotfilesPath log --root --patch --unified=1000000 --format= --no-color --no-ext-diff --no-textconv -- pwsh/Microsoft.PowerShell_profile.ps1 2> $null
        if ($LASTEXITCODE -ne 0) {
            return
        }
    } catch {
        # A git.exe that can't start
        return
    } finally {
        if ($null -ne $diffOptions) {
            $env:GIT_DIFF_OPTS = $diffOptions
        }
        if ([Console]::OutputEncoding -ne $consoleEncoding) {
            [Console]::OutputEncoding = $consoleEncoding
        }
    }
    # Each commit's diff, with the whole file as context, is one hunk, whose context and added
    # lines are the file as that commit left it. A diff in more than one hunk holds only parts
    # of the file, so it's left out.
    $version = $null
    $hunks = 0
    $linesLeft = 0
    foreach ($line in @($diff) + 'diff --git') {
        if ($linesLeft -gt 0) {
            # git writes an empty context line as an empty line with diff.suppressBlankEmpty.
            # Removed lines, and "\ No newline at end of file", are only in the version before.
            if ($line -match '^[ +]' -or $line.Length -eq 0) {
                $version.Add(($line -replace '^[ +]'))
                $linesLeft--
            }
        } elseif ($line.StartsWith('diff --git')) {
            if ($hunks -eq 1 -and $version.Count -gt 0) {
                ConvertTo-ComparableText ($version -join "`n")
            }
            $hunks = 0
        } elseif ($line -match '^@@ -\S+ \+\d+(?:,(\d+))? @@') {
            # A hunk's header gives the number of lines in the new version: 1 when it leaves it
            # out, and 0 for a commit that deleted the file.
            $hunks++
            $linesLeft = if ($Matches[1]) { [int]$Matches[1] } else { 1 }
            $version = New-Object System.Collections.Generic.List[string]
        }
    }
}

function Write-Profile([string]$Path, [string]$Text) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

$pwsh = Find-Program pwsh.exe
if (-not $pwsh) {
    Install-WingetPackage -Id Microsoft.PowerShell -Name 'PowerShell 7' -For 'for the shared PowerShell profile' `
        -Missing "so the shared PowerShell profile wasn't set up" `
        -Done 'Close and reopen your terminal, and use PowerShell 7, pwsh, from now on.' -Test { Find-Program pwsh.exe } `
        -OnPath 'Turn on its pwsh.exe alias in Settings, under Apps, Advanced app settings, App execution aliases, or add its folder, such as C:\Program Files\PowerShell\7, to your PATH, then rerun install.ps1.'
    $pwsh = Find-Program pwsh.exe
    if (-not $pwsh) {
        return
    }
}

# Ask PowerShell 7 where its profile is. That follows a Documents folder that OneDrive or a
# policy moved, and is the console's profile even when this runs in another host, such as
# VS Code's.
$profilePath = (& $pwsh.Source -NoLogo -NoProfile -NonInteractive -Command '$PROFILE.CurrentUserCurrentHost' | Select-Object -Last 1)
if ($LASTEXITCODE -ne 0 -or -not $profilePath) {
    Write-Warning "Couldn't get PowerShell 7's profile path from $($pwsh.Source), so the shared profile wasn't added"
    return
}
$profilePath = $profilePath.Trim()

$header = '# Shared profile from the dotfiles repo. Add settings for this machine below.'
# EscapeSingleQuotedStringContent also doubles the curly quotes that PowerShell reads as
# single quotes, such as the one in O'Brien written with a typographic apostrophe.
$loadLine = ". '" + [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($sharedProfile) + "'"
$sharedText = [System.IO.File]::ReadAllText($sharedProfile)
$currentProfile = ''
if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
    # A profile that is the shared profile itself, through a link to it or to its folder, or a
    # link on the repo's side, needs nothing. Adding the line would change the repo's file, and
    # make it run itself.
    $sameBytes = (Get-FileHash -LiteralPath $profilePath).Hash -eq (Get-FileHash -LiteralPath $sharedProfile).Hash
    if ($sameBytes -and (Test-SameFile $profilePath $sharedProfile)) {
        return
    }
    # A profile saved in another encoding than UTF-8, such as the ANSI code page, would lose
    # its other characters if rewritten.
    try {
        $currentProfile = [System.IO.File]::ReadAllText($profilePath, (New-Object System.Text.UTF8Encoding $false, $true))
    } catch [System.Text.DecoderFallbackException] {
        Write-Warning "$profilePath isn't saved as UTF-8, so the shared profile wasn't added to it. Save it as UTF-8, then rerun install.ps1."
        return
    }
}

# A copy of the shared profile, whether copied by hand or kept below the line by an earlier
# install.ps1, runs after the shared profile, so it overrides it, and goes stale as the repo
# changes. So a profile that's only a copy of the shared profile, as it is now or as any commit
# left it, gets the line in its place. Only a copy with the shared profile's functions can
# override them, so a profile of this machine's own settings, without any, never starts git.
$rest = ConvertTo-ComparableText $currentProfile
$lines = @($rest -split "`n")
$start = if ($lines[0] -ceq $header) { 1 } else { 0 }
if ($start -lt $lines.Count -and $lines[$start] -eq $loadLine) {
    $rest = ConvertTo-ComparableText (($lines | Select-Object -Skip ($start + 1)) -join "`n")
}
if ($rest -and ($rest -ceq (ConvertTo-ComparableText $sharedText) -or
        ($rest -match $functionPattern -and (Get-SharedProfileHistory) -ccontains $rest))) {
    $backup = "$profilePath.bak"
    for ($n = 2; Test-Path -LiteralPath $backup; $n++) {
        $backup = "$profilePath.$n.bak"
    }
    [System.IO.File]::Copy($profilePath, $backup)
    Write-Profile $profilePath "$header`n$loadLine`n"
    Write-Output "PowerShell 7 now loads the shared profile, through $profilePath, instead of the copy of it that was there, which is now in $backup"
    # Older versions of the shared profile set variables for one machine, such as Azure
    # subscription IDs, which now go in env.local, as on the other machines (env/install.sh).
    $envLocal = Join-Path $HOME '.config\dotfiles\env.local'
    $setElsewhere = @([regex]::Matches($sharedText, '(?im)^\s*\$env:(\w+)\s*=') | ForEach-Object { $_.Groups[1].Value })
    foreach ($envFile in (Join-Path $dotfilesPath 'env\env.sh'), $envLocal) {
        if (Test-Path -LiteralPath $envFile -PathType Leaf) {
            $setElsewhere += @([regex]::Matches([System.IO.File]::ReadAllText($envFile), '(?m)^\s*export\s+(\w+)=\S') | ForEach-Object { $_.Groups[1].Value })
        }
    }
    $variables = @([regex]::Matches($rest, '(?im)^\s*\$env:(\w+)\s*=') | ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $setElsewhere -notcontains $_ } | Sort-Object -Unique)
    if ($variables.Count -gt 0) {
        $them, $values = if ($variables.Count -eq 1) { 'it', 'Its value is' } else { 'them', 'Their values are' }
        Write-Warning "The copy set $($variables -join ', '), which the shared profile no longer sets. To keep $them for this machine, add $them to $envLocal as export NAME=value lines. $values in $backup."
    }
    return
}

if (($currentProfile -split '\r?\n') -notcontains $loadLine) {
    $newProfile = "$header`n$loadLine`n"
    if ($currentProfile.Length -gt 0) {
        $newProfile += "`n$currentProfile"
    }
    Write-Profile $profilePath $newProfile
    Write-Output "PowerShell 7 now loads the shared profile, through $profilePath"
}

# Anything else in the profile is this machine's, and stays. But a function that it defines
# after the line, as the shared profile does, replaces the shared one: as from a copy of the
# shared profile with settings added to it, which this can't take apart.
$sharedFunctions = @([regex]::Matches($sharedText, $functionPattern) | ForEach-Object { $_.Groups[1].Value })
$afterLoadLine = @($currentProfile -split [regex]::Escape($loadLine), 2)[-1]
$redefined = @([regex]::Matches($afterLoadLine, $functionPattern) | ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $sharedFunctions -contains $_ } | Sort-Object -Unique)
if ($redefined.Count -gt 0) {
    # dotfiles first, which brings the updates
    $names = @($redefined | Where-Object { $_ -eq 'dotfiles' }) + @($redefined | Where-Object { $_ -ne 'dotfiles' })
    $named = if ($names.Count -eq 1) {
        "$($names[0]) function"
    } elseif ($names.Count -le 3) {
        "$($names[0..($names.Count - 2)] -join ', ') and $($names[-1]) functions"
    } else {
        "$($names[0]), $($names[1]) and $($names.Count - 2) more functions"
    }
    Write-Warning "PowerShell 7's profile defines the shared profile's $named again after the line that loads it, so the shared versions don't run. If they're from an old copy of the shared profile, delete that copy, and keep only this machine's settings. To replace a function on purpose, define it without global:. Profile: $profilePath"
}
