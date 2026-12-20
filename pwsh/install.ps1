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
$functionPattern = '(?im)^[ \t]*function[ \t]+global:([\w-]+)'

# Text to compare profiles by: with LF line endings, and without spaces at the ends of lines
# or blank lines at the start and end, so a copy that an editor saved differently matches.
function ConvertTo-ComparableText([string]$Text) {
    # Only from the start of a run, which keeps a long run of spaces inside a line linear in
    # Windows PowerShell 5.1
    ($Text -replace '(?<![ \t\r])[ \t\r]+(?=\n|$)').Trim("`n")
}

# Whether two paths are one file, through a link on either side: a symbolic link, a junction
# to one of its folders, or a hard link. Windows won't open a file for writing while another
# handle to it shares only reading, on a local disk or an SMB share; some other network file
# systems share by path instead. A file this can't open for writing counts as one too, so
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
# it. None without git, or without the history, as in a download of the repo, which might be
# in another repo's folder.
function Get-SharedProfileHistory {
    $git = Get-Command git.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $git -or -not (Test-Path -LiteralPath (Join-Path $dotfilesPath '.git'))) {
        return
    }
    # A git that fails, such as in a repo that another user owns, only leaves the history out,
    # even if a profile asks PowerShell 7 to stop on a native command's exit code.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $consoleEncoding = [Console]::OutputEncoding
    # GIT_DIFF_OPTS would override --unified, and the others but the last would read another
    # repo's history. A clone without old versions' contents, such as a blobless one, fetches
    # them, without asking for a password. --text is for a gitattributes file that marks .ps1
    # files -diff.
    $gitVariables = @{}
    foreach ($name in 'GIT_DIFF_OPTS', 'GIT_DIR', 'GIT_WORK_TREE', 'GIT_COMMON_DIR', 'GIT_OBJECT_DIRECTORY', 'GIT_TERMINAL_PROMPT', 'GCM_INTERACTIVE') {
        $gitVariables[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    try {
        foreach ($name in $gitVariables.Keys) {
            Remove-Item -LiteralPath "Env:$name" -ErrorAction Ignore
        }
        $env:GIT_TERMINAL_PROMPT = '0'
        $env:GCM_INTERACTIVE = 'never'
        # As in update.ps1, read git's output as UTF-8, not in the console's code page. A host
        # without a console, such as the ISE, can't change its encoding.
        try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
        $diff = & $git.Source -C $dotfilesPath log --root --patch --text --unified=1000000 --format= --no-color --no-ext-diff --no-textconv --no-show-signature -- pwsh/Microsoft.PowerShell_profile.ps1 2> $null
        if ($LASTEXITCODE -ne 0) {
            return
        }
    } catch {
        # A git.exe that can't start
        return
    } finally {
        # Not SetEnvironmentVariable, which PowerShell would pass "" to for $null
        foreach ($name in $gitVariables.Keys) {
            if ($null -eq $gitVariables[$name]) {
                Remove-Item -LiteralPath "Env:$name" -ErrorAction Ignore
            } else {
                Set-Item -LiteralPath "Env:$name" -Value $gitVariables[$name]
            }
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

# A, B and C, or past three, A, B and 2 more
function Join-Words([string[]]$Words) {
    if ($Words.Count -gt 3) { $Words = $Words[0], $Words[1], "$($Words.Count - 2) more" }
    if ($Words.Count -le 1) { return $Words -join '' }
    "$($Words[0..($Words.Count - 2)] -join ', ') and $($Words[-1])"
}

# A clone's pwsh folder holds install.sh next to the shared profile, as it has since the first
# commit
function Test-PwshFolder([string]$Folder) {
    Test-Path -LiteralPath (Join-Path $Folder 'install.sh') -PathType Leaf
}

# Writes into the file, rather than replacing it as WriteAllText and WriteAllBytes do, which
# Windows refuses for a hidden or system file
function Write-File([string]$Path, [byte[]]$Bytes) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    $stream = [System.IO.File]::Open($Path, 'OpenOrCreate', 'Write', 'Read')
    try {
        $stream.SetLength(0)
        $stream.Write($Bytes, 0, $Bytes.Length)
    } finally {
        $stream.Dispose()
    }
}

function Write-Profile([string]$Path, [string]$Text) {
    Write-File $Path ((New-Object System.Text.UTF8Encoding $false).GetBytes($Text))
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
$sharedFunctions = @([regex]::Matches($sharedText, $functionPattern) | ForEach-Object { $_.Groups[1].Value })
$profileFolder = Split-Path -Parent $profilePath
$currentProfile = ''
$linked = $false
if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
    # A profile that is a link, or in a folder that is one, may be a file somewhere else, such as
    # the shared profile in this clone or another one. So may one in a folder with the rest of a
    # clone's pwsh folder, which the clone may link to. Such a profile stays as before: left
    # alone with the shared profile's text, and otherwise given the line.
    $linked = (Get-Item -LiteralPath $profilePath -Force).LinkType -in 'SymbolicLink', 'HardLink' -or
        (Get-Item -LiteralPath $profileFolder -Force).LinkType -in 'SymbolicLink', 'Junction' -or
        (Test-PwshFolder $profileFolder)
    # One with the shared profile's text needs nothing, as before, when it may be the shared
    # profile itself. Adding the line would change the clone's file, and might make it run itself.
    $sameBytes = (Get-FileHash -LiteralPath $profilePath).Hash -eq (Get-FileHash -LiteralPath $sharedProfile).Hash
    if ($sameBytes -and ($linked -or (Test-SameFile $profilePath $sharedProfile))) {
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
# left it, gets the line in its place, unless it may be a file somewhere else. Only a copy with the shared profile's functions can
# override them, so a profile of this machine's own settings, without those, never starts git.
$rest = ConvertTo-ComparableText $currentProfile
$lines = @($rest -split "`n")
$start = if ($lines[0] -ceq $header) { 1 } else { 0 }
if ($start -lt $lines.Count -and $lines[$start] -eq $loadLine) {
    $rest = ConvertTo-ComparableText (($lines | Select-Object -Skip ($start + 1)) -join "`n")
}
# Every version of the shared profile but the first defines some of its functions as it does
# now, so a profile that doesn't is no copy of it.
$definesShared = @([regex]::Matches($rest, $functionPattern) | Where-Object { $sharedFunctions -contains $_.Groups[1].Value }).Count -gt 0
$isCurrent = $rest -and $rest -ceq (ConvertTo-ComparableText $sharedText)
if (-not $linked -and ($isCurrent -or ($definesShared -and (Get-SharedProfileHistory) -ccontains $rest))) {
    # Check the profile can be written, such as that it isn't read-only, before a backup that
    # each rerun would add to
    try {
        [System.IO.File]::Open($profilePath, 'Open', 'Write', 'ReadWrite').Dispose()
    } catch {
        $quoted = [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($profilePath)
        Write-Warning "$profilePath can't be written, maybe because it's read-only, so the copy of the shared profile in it wasn't replaced. To make it writable, run this, then rerun install.ps1:`n    Set-ItemProperty -LiteralPath '$quoted' -Name IsReadOnly -Value `$false"
        return
    }
    $backup = "$profilePath.bak"
    for ($n = 2; Test-Path -LiteralPath $backup; $n++) {
        $backup = "$profilePath.$n.bak"
    }
    try {
        [System.IO.File]::Copy($profilePath, $backup)
    } catch {
        Write-Warning "Couldn't back up $profilePath to $backup, so its copy of the shared profile wasn't replaced: $($_.Exception.GetBaseException().Message) Fix that, then rerun install.ps1."
        return
    }
    # A hidden profile's backup is shown, so it can be found
    try {
        [System.IO.File]::SetAttributes($backup, [System.IO.File]::GetAttributes($backup) -band -bnot [System.IO.FileAttributes]'Hidden, System')
    } catch {
    }
    # Older versions of the shared profile set variables for one machine, such as Azure
    # subscription IDs. The copy's lines for those that nothing shared sets now stay, below the
    # line, as this machine's settings, so a profile that OneDrive syncs keeps them on each PC.
    $setElsewhere = @([regex]::Matches($sharedText, '(?im)^[ \t]*\$env:(\w+)[ \t]*=') | ForEach-Object { $_.Groups[1].Value })
    $envSh = Join-Path $dotfilesPath 'env\env.sh'
    if (Test-Path -LiteralPath $envSh -PathType Leaf) {
        $setElsewhere += @([regex]::Matches([System.IO.File]::ReadAllText($envSh), '(?m)^[ \t]*export[ \t]+(\w+)=\S') | ForEach-Object { $_.Groups[1].Value })
    }
    $kept = @([regex]::Matches($rest, '(?im)^\$env:(\w+)[ \t]*=.*$') | Where-Object { $setElsewhere -notcontains $_.Groups[1].Value })
    $written = "$header`n$loadLine`n"
    if ($kept.Count -gt 0) {
        $written += "`n" + (($kept | ForEach-Object { $_.Value }) -join "`n") + "`n"
    }
    try {
        Write-Profile $profilePath $written
    } catch {
        Write-Warning "Couldn't write ${profilePath}: $($_.Exception.GetBaseException().Message) The copy of the shared profile that was in it is kept in $backup. Fix that, then rerun install.ps1."
        return
    }
    # On a file system that shares a file by its path, not by the file, as some network ones do,
    # Test-SameFile can't see a link, and the line went into the shared profile itself, which
    # would then run itself. It gets its text back.
    if ([System.IO.File]::ReadAllText($sharedProfile) -ceq $written) {
        Write-File $sharedProfile ([System.IO.File]::ReadAllBytes($backup))
        Remove-Item -LiteralPath $backup
        Write-Warning "$profilePath is the shared profile itself, through a link, so it was left as it was"
        return
    }
    $message = "PowerShell 7 now loads the shared profile, through $profilePath, in place of the copy of it that was there, which would go stale. The copy is kept in $backup."
    if ($kept.Count -gt 0) {
        $names = Join-Words @($kept | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $message += if ($kept.Count -eq 1) {
            " Its line for $names, which the shared profile no longer sets, stays below the line that loads it."
        } else {
            " Its lines for $names, which the shared profile no longer sets, stay below the line that loads it."
        }
    }
    Write-Output $message
    return
}

if ($lines -notcontains $loadLine) {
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
$afterLoadLine = @($currentProfile -split [regex]::Escape($loadLine), 2)[-1]
$redefined = @([regex]::Matches($afterLoadLine, $functionPattern) | ForEach-Object { $_.Groups[1].Value } |
    Where-Object { $sharedFunctions -contains $_ } | Sort-Object -Unique)
if ($redefined.Count -gt 0) {
    # dotfiles first, which brings the updates
    $names = @($redefined | Where-Object { $_ -eq 'dotfiles' }) + @($redefined | Where-Object { $_ -ne 'dotfiles' })
    if ($names.Count -eq 1) {
        $named, $outcome = "$($names[0]) function", "the shared version doesn't run. If it's"
        $onPurpose = "To replace it on purpose, define it as function $($names[0]) { ... }"
    } else {
        $named, $outcome = "$(Join-Words $names) functions", "the shared versions don't run. If they're"
        $onPurpose = 'To replace one on purpose, define it as function name { ... }'
    }
    $where = if ($linked) { " It's a link, or in a linked folder or a clone's pwsh folder: if that copy is another clone's shared profile, remove the link instead." } else { '' }
    Write-Warning "PowerShell 7's profile defines the shared profile's $named again after the line that loads it, so $outcome from an old copy of the shared profile, delete that copy and keep only this machine's settings. $onPurpose, without global:. Profile: $profilePath.$where"
}
