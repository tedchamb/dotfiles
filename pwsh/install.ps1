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

# A, B and C
function Join-Words([string[]]$Words) {
    if ($Words.Count -le 1) { return $Words -join '' }
    "$($Words[0..($Words.Count - 2)] -join ', ') and $($Words[-1])"
}

# Writes into the file, rather than replacing it as WriteAllText does, which Windows refuses
# for a hidden or system file
# A clone's pwsh folder holds install.sh next to the shared profile, as it has since the first
# commit
function Test-PwshFolder([string]$Folder) {
    Test-Path -LiteralPath (Join-Path $Folder 'install.sh') -PathType Leaf
}

function Write-Profile([string]$Path, [string]$Text) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    $bytes = (New-Object System.Text.UTF8Encoding $false).GetBytes($Text)
    $stream = [System.IO.File]::Open($Path, 'OpenOrCreate', 'Write', 'Read')
    try {
        $stream.SetLength(0)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally {
        $stream.Dispose()
    }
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
$hardLink = $false
$linkedFolder = $false
$repoFolder = $false
$inClone = $false
if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
    # A profile may be a file in a clone, such as the shared profile in this clone or another
    # one, through a link on either side: when its folder is a clone's pwsh folder, as when it
    # links to one or a clone's links to it, or it's a symbolic link to a file in one. A hard
    # link's other names can't be seen, so one may be too. A link to anything else, such as a
    # folder of this machine's own, is a plain profile.
    $item = Get-Item -LiteralPath $profilePath -Force
    $hardLink = $item.LinkType -eq 'HardLink'
    $linkedFolder = (Get-Item -LiteralPath $profileFolder -Force).LinkType -in 'SymbolicLink', 'Junction'
    $repoFolder = Test-PwshFolder $profileFolder
    $inClone = $repoFolder -or $hardLink
    if (-not $inClone -and $item.LinkType -eq 'SymbolicLink') {
        $target = [string]@($item.Target)[0]
        $inClone = -not $target -or (Test-PwshFolder (Split-Path -Parent ([System.IO.Path]::Combine($profileFolder, $target))))
    }
    # One with the shared profile's text, there or in this clone, needs nothing, as before.
    # Adding the line would change the clone's file, and might make it run itself.
    $sameBytes = (Get-FileHash -LiteralPath $profilePath).Hash -eq (Get-FileHash -LiteralPath $sharedProfile).Hash
    if ($sameBytes -and ($inClone -or (Test-SameFile $profilePath $sharedProfile))) {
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
# In a clone, a copy of the shared profile, older or newer, is that clone's tracked file, which
# the line mustn't go into. One that loads this clone's shared profile already stays as it is,
# with the warning below for the functions its copy defines again.
if ($inClone -and ($definesShared -or $isCurrent)) {
    if ($lines -notcontains $loadLine) {
        if ($repoFolder -and -not $linkedFolder) {
            Write-Warning "$profileFolder holds a copy of the repo's pwsh folder, maybe another clone's that links to it, so $profilePath wasn't changed. To load this clone's shared profile instead, move that folder back to its clone, then rerun install.ps1."
        } elseif ($repoFolder) {
            Write-Warning "$profileFolder is a link to a folder with a copy of the shared profile, maybe another clone's, so $profilePath wasn't changed. To load this clone's shared profile instead, remove the link, such as with cmd /c rmdir `"$profileFolder`", which keeps the folder it links to, then rerun install.ps1."
        } else {
            $yours = if ($hardLink) { " If the file it links to is this machine's own, not a clone's, delete the copy from it instead." } else { '' }
            Write-Warning "$profilePath is a link to a copy of the shared profile, maybe another clone's, so it wasn't changed. To load this clone's shared profile instead, delete the link, which keeps the file it links to, then rerun install.ps1.$yours"
        }
        return
    }
} elseif ($isCurrent -or ($definesShared -and (Get-SharedProfileHistory) -ccontains $rest)) {
    # Check the profile can be written, such as that it isn't read-only, before a backup that
    # each rerun would add to
    try {
        [System.IO.File]::Open($profilePath, 'Open', 'Write', 'ReadWrite').Dispose()
    } catch {
        $quoted = [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($profilePath)
        Write-Warning "$profilePath can't be written, maybe because it's read-only, so the copy of the shared profile in it wasn't replaced. To make it writable, run Set-ItemProperty -LiteralPath '$quoted' -Name IsReadOnly -Value `$false, then rerun install.ps1."
        return
    }
    $backup = "$profilePath.bak"
    for ($n = 2; Test-Path -LiteralPath $backup; $n++) {
        $backup = "$profilePath.$n.bak"
    }
    # A hidden profile's backup is shown, so it can be found
    try {
        [System.IO.File]::Copy($profilePath, $backup)
        [System.IO.File]::SetAttributes($backup, [System.IO.File]::GetAttributes($backup) -band -bnot [System.IO.FileAttributes]'Hidden, System')
    } catch {
        Write-Warning "$profilePath couldn't be backed up to $backup, so the copy of the shared profile in it wasn't replaced. $($_.Exception.Message) Fix that, then rerun install.ps1."
        return
    }
    $written = "$header`n$loadLine`n"
    try {
        Write-Profile $profilePath $written
    } catch {
        Write-Warning "$profilePath couldn't be written. $($_.Exception.Message) The copy of the shared profile that was in it is kept in $backup. Fix that, then rerun install.ps1."
        return
    }
    # On a file system that shares a file by its path, not by the file, as some network ones do,
    # Test-SameFile can't see a link, and the line went into the shared profile itself, which
    # would then run itself. It gets its text back.
    if ([System.IO.File]::ReadAllText($sharedProfile) -ceq $written) {
        [System.IO.File]::WriteAllBytes($sharedProfile, [System.IO.File]::ReadAllBytes($backup))
        Remove-Item -LiteralPath $backup
        Write-Warning "$profilePath is the shared profile itself, through a link, so it was left as it was"
        return
    }
    Write-Output "PowerShell 7 now loads the shared profile, through $profilePath, in place of the copy of it that was there, which would go stale. The copy is kept in $backup."
    # Older versions of the shared profile set variables for one machine, such as Azure
    # subscription IDs, which now go in env.local, as on the other machines (env/install.sh).
    $envLocal = Join-Path $HOME '.config\dotfiles\env.local'
    $setElsewhere = @([regex]::Matches($sharedText, '(?im)^[ \t]*\$env:(\w+)[ \t]*=') | ForEach-Object { $_.Groups[1].Value })
    foreach ($envFile in (Join-Path $dotfilesPath 'env\env.sh'), $envLocal) {
        if (Test-Path -LiteralPath $envFile -PathType Leaf) {
            $setElsewhere += @([regex]::Matches([System.IO.File]::ReadAllText($envFile), '(?m)^[ \t]*export[ \t]+(\w+)=\S') | ForEach-Object { $_.Groups[1].Value })
        }
    }
    $variables = @([regex]::Matches($rest, '(?im)^[ \t]*\$env:(\w+)[ \t]*=') | ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $setElsewhere -notcontains $_ } | Sort-Object -Unique)
    if ($variables.Count -gt 0) {
        $keep = if ($variables.Count -eq 1) {
            "To keep it on this machine, add export $($variables[0])=<value> to $envLocal. Its value is in $backup."
        } else {
            "To keep them on this machine, add a line for each to $envLocal, such as export $($variables[0])=<value>. Their values are in $backup."
        }
        Write-Warning "The replaced copy set $(Join-Words $variables), which the shared profile no longer sets. $keep This note isn't shown again."
    }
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
        $listed = if ($names.Count -le 3) { $names } else { $names[0], $names[1], "$($names.Count - 2) more" }
        $named, $outcome = "$(Join-Words $listed) functions", "the shared versions don't run. If they're"
        $onPurpose = 'To replace one on purpose, define it as function name { ... }'
    }
    Write-Warning "PowerShell 7's profile defines the shared profile's $named again after the line that loads it, so $outcome from an old copy of the shared profile, delete that copy and keep only this machine's settings. $onPurpose, without global:. Profile: $profilePath"
}
