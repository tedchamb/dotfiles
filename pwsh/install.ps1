#!/usr/bin/env pwsh

# Loads the shared PowerShell profile, pwsh/Microsoft.PowerShell_profile.ps1, in PowerShell 7
# on Windows. pwsh/install.sh links the profile on macOS and Linux; on Windows, making a link
# needs Developer Mode or admin rights. So this adds a line at the top of PowerShell's own
# profile that runs the shared one, and keeps the rest of the file for settings for this
# machine. A profile that's only a copy of the shared one, which would go stale, gets the line
# in place of the copy. Runs in PowerShell 7 and in Windows PowerShell 5.1, and installs
# PowerShell 7 with winget when it's missing. Windows PowerShell 5.1 has its own profile,
# which this leaves alone.

$ErrorActionPreference = 'Stop'

$dotfilesPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $dotfilesPath 'lib\winget.ps1')
$sharedProfile = Join-Path $dotfilesPath 'pwsh\Microsoft.PowerShell_profile.ps1'

# Text to compare profiles by: with LF line endings, and without spaces at the ends of lines
# or blank lines at the start and end, so a copy that an editor saved differently matches.
function ConvertTo-ComparableText([string]$Text) {
    ($Text -replace '[ \t\r]+(?=\n|$)').Trim("`n")
}

# Whether a file is reached through a link: it's a symbolic link or one of several hard links
# to the same file, or one of its folders is a junction or a symbolic link.
function Test-LinkedPath([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.LinkType) {
        return $true
    }
    for ($folder = $item.Directory; $folder; $folder = $folder.Parent) {
        if ($folder.LinkType) {
            return $true
        }
    }
    return $false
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
    try {
        # As in update.ps1, read git's output as UTF-8, not in the console's code page. A host
        # without a console, such as the ISE, can't change its encoding.
        try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
        # Each commit's diff, with the whole file as context: one hunk, whose context and added
        # lines are the file as that commit left it.
        $diff = & $git.Source -C $dotfilesPath log --root --patch --unified=1000000 --format= --no-color --no-ext-diff --no-textconv -- pwsh/Microsoft.PowerShell_profile.ps1 2> $null
        if ($LASTEXITCODE -ne 0) {
            return
        }
    } catch {
        # A git.exe that can't start
        return
    } finally {
        if ([Console]::OutputEncoding -ne $consoleEncoding) {
            [Console]::OutputEncoding = $consoleEncoding
        }
    }
    $version = $null
    $linesLeft = 0
    foreach ($line in $diff) {
        if ($linesLeft -gt 0) {
            # git writes an empty context line as an empty line with diff.suppressBlankEmpty.
            # Removed lines, and "\ No newline at end of file", are only in the version before.
            if ($line -match '^[ +]' -or $line.Length -eq 0) {
                $version.Add(($line -replace '^[ +]'))
                $linesLeft--
                if ($linesLeft -eq 0) {
                    ConvertTo-ComparableText ($version -join "`n")
                }
            }
        } elseif ($line -match '^@@ -\S+ \+\d+(?:,(\d+))? @@') {
            # A hunk's header gives the number of lines in the new version: 1 when it leaves it
            # out, and 0 for a commit that deleted the file.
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
    # A profile that is the shared one, through a link to it or to its folder, or a hard link,
    # needs nothing. Adding the line would change the repo's file, and make it run itself.
    $sameBytes = (Get-FileHash -LiteralPath $profilePath).Hash -eq (Get-FileHash -LiteralPath $sharedProfile).Hash
    if ($sameBytes -and (Test-LinkedPath $profilePath)) {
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
# changes. A copy of the shared profile as it is now, or as any commit left it, holds no
# settings of this machine's, so the line takes its place.
$rest = ConvertTo-ComparableText $currentProfile
$lines = @($rest -split "`n")
$start = if ($lines[0] -ceq $header) { 1 } else { 0 }
if ($start -lt $lines.Count -and $lines[$start] -eq $loadLine) {
    $rest = ConvertTo-ComparableText (($lines | Select-Object -Skip ($start + 1)) -join "`n")
}
if ($rest -and ($rest -ceq (ConvertTo-ComparableText $sharedText) -or (Get-SharedProfileHistory) -ccontains $rest)) {
    Write-Profile $profilePath "$header`n$loadLine`n"
    Write-Output "PowerShell 7 now loads the shared profile, through $profilePath, instead of the copy of it that was there"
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
$functionPattern = '(?im)^\s*function\s+global:([\w-]+)'
$sharedFunctions = @([regex]::Matches($sharedText, $functionPattern) | ForEach-Object { $_.Groups[1].Value })
$afterLoadLine = @($currentProfile -split [regex]::Escape($loadLine), 2)[-1]
$redefined = @([regex]::Matches($afterLoadLine, $functionPattern) | ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $sharedFunctions -contains $_ } | Sort-Object -Unique)
if ($redefined.Count -gt 0) {
    Write-Warning "$profilePath defines $($redefined -join ', ') again after the line that loads the shared profile, so they replace the shared ones. If they're from an old copy of the shared profile, delete that copy, and keep only the settings for this machine."
}
