#!/usr/bin/env pwsh

# Sets up Claude Code on Windows with the shared instructions and settings in claude/, as
# claude/install.sh does on macOS and Linux. The files Claude Code reads stay real files on
# each machine, so settings for one machine, and anything Claude Code writes there, stay out
# of this public repo. Runs in PowerShell 7 and in Windows PowerShell 5.1.

$ErrorActionPreference = 'Stop'

$dotfilesPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $dotfilesPath 'lib\winget.ps1')
$claudeHome = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }

# Writes UTF-8 without a byte order mark, which JSON readers reject. Writing to the existing
# file keeps its permissions.
function Write-Utf8NoBom([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# Reads a file saved as UTF-8, or as UTF-16 with a byte order mark. Returns $null for one
# saved in another encoding, such as the ANSI code page, whose other characters rewriting it
# would lose.
function Read-Utf8File([string]$Path) {
    try {
        return [System.IO.File]::ReadAllText($Path, (New-Object System.Text.UTF8Encoding $false, $true))
    } catch [System.Text.DecoderFallbackException] {
        return $null
    }
}

# Claude Code reads the profile's CLAUDE.md in every project. It imports the shared
# instructions in claude/CLAUDE.md. On Windows, an import needs forward slashes, and a space
# in its path needs a backslash before it.
$userInstructions = Join-Path $claudeHome 'CLAUDE.md'
$sharedInstructions = Join-Path $dotfilesPath 'claude\CLAUDE.md'
$importLine = '@' + (($sharedInstructions -replace '\\', '/') -replace ' ', '\ ')
$currentInstructions = ''
if (Test-Path -LiteralPath $userInstructions -PathType Leaf) {
    $currentInstructions = Read-Utf8File $userInstructions
}
if ($null -eq $currentInstructions) {
    Write-Warning "$userInstructions isn't saved as UTF-8, so the shared instructions weren't added to it. Save it as UTF-8, then rerun install.ps1."
} elseif ($currentInstructions.Length -gt 0 -and
    (Get-FileHash -LiteralPath $userInstructions).Hash -eq (Get-FileHash -LiteralPath $sharedInstructions).Hash) {
    # It's the shared file, through a link to it or to its folder, or a copy of it. Claude
    # Code reads the shared instructions already, and adding the import would change the
    # repo's file.
} elseif (($currentInstructions -split '\r?\n') -notcontains $importLine) {
    # Import the shared instructions first, then keep what the file had. Claude Code strips
    # HTML comments before reading the file, so the comment costs no context.
    $newInstructions = "<!-- Shared instructions from the dotfiles repo. Add instructions for this machine below. -->`n$importLine`n"
    if ($currentInstructions.Length -gt 0) {
        $newInstructions += "`n$currentInstructions"
    }
    New-Item -ItemType Directory -Force -Path $claudeHome | Out-Null
    Write-Utf8NoBom $userInstructions $newInstructions
    Write-Output "Claude Code now reads the shared instructions in claude/CLAUDE.md, through $userInstructions"
}

# Claude Code runs the status line and hooks through Git Bash when Git for Windows is
# installed, and through PowerShell otherwise, which can't run the shared bash scripts. Find
# Git Bash as Claude Code does: CLAUDE_CODE_GIT_BASH_PATH, or else next to git.exe, or else
# in the folder Git for Windows installs to for everyone on this PC, where it is when it's set
# to leave git off PATH.
function Find-GitBash {
    if ($env:CLAUDE_CODE_GIT_BASH_PATH -and (Test-Path -LiteralPath $env:CLAUDE_CODE_GIT_BASH_PATH -PathType Leaf)) {
        return $env:CLAUDE_CODE_GIT_BASH_PATH
    }
    $candidates = @()
    $git = Find-Program git.exe
    if ($git) {
        # git.exe is in Git's cmd or bin folder, or in mingw64\bin; bash.exe is in its bin folder.
        $gitFolder = Split-Path -Parent $git.Source
        $candidates += (Join-Path $gitFolder 'bash.exe'), (Join-Path $gitFolder '..\bin\bash.exe'), (Join-Path $gitFolder '..\..\bin\bash.exe')
    }
    # ProgramW6432 is the 64-bit Program Files folder, also in a 32-bit PowerShell, where
    # ProgramFiles is the x86 one.
    foreach ($programFiles in $env:ProgramW6432, $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        if ($programFiles) {
            $candidates += Join-Path $programFiles 'Git\bin\bash.exe'
        }
    }
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }
    return $null
}

# A path as a Git Bash command: forward slashes, since bash reads a backslash as an escape,
# and in single quotes when it has a space or another character bash would read.
function ConvertTo-BashCommand([string]$Path) {
    $command = $Path -replace '\\', '/'
    if ($command -match '^[A-Za-z0-9_./:-]+$') {
        return $command
    }
    return "'" + ($command -replace "'", "'\''") + "'"
}

# Whether a status line or hook command runs this repo's script, perhaps from an earlier
# checkout, so it's replaced.
function Test-SharedScript($Command, [string]$Script) {
    if ($null -eq $Command) {
        return $false
    }
    $path = ([string]$Command).Trim().Trim("'", '"') -replace '\\', '/'
    return $path.EndsWith("/claude/$Script")
}

# Sets a property in place, as jq does, so the file keeps its order and a rerun changes
# nothing.
function Set-JsonProperty($Object, [string]$Name, $Value) {
    if ($Object.PSObject.Properties[$Name]) {
        $Object.$Name = $Value
    } else {
        $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
    }
}

# PowerShell 7 reads strings that look like dates as dates, and would write them back
# differently. -DateKind String, from PowerShell 7.5, keeps them as they are.
$convertFromJsonOptions = @{}
if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
    $convertFromJsonOptions.DateKind = 'String'
}

# Claude Code's settings have no way to include another file, so the shared ones are merged
# into the profile's settings.json, keeping the rest of it: the status line in
# claude/statusline.sh, unless this machine has a status line of its own, and the
# notification hook in claude/notify.sh. Permission rules stay each machine's own.
$userSettings = Join-Path $claudeHome 'settings.json'
$reopen = 'Close and reopen the app Claude Code runs in, such as Windows Terminal, VS Code or the Claude app,'
# winget installs Git for Windows for you or for everyone on this PC, as its settings say.
# For everyone, Windows asks for an administrator's approval.
$gitBash = Find-GitBash
if (-not $gitBash) {
    Install-WingetPackage -Id Git.Git -Name 'Git for Windows' -For 'for Claude Code''s status line and notifications, which run in Git Bash' `
        -Missing "so Claude Code's shared status line and notifications weren't added to $userSettings" `
        -Done "$reopen so it finds Git Bash." -Test { Find-GitBash } `
        -OnPath 'Add its cmd folder to your PATH, or set CLAUDE_CODE_GIT_BASH_PATH to its bin\bash.exe as an environment variable for your account, then reopen the terminal and rerun install.ps1. Git installed for you alone is in %LOCALAPPDATA%\Programs\Git, which any program you run can change, so don''t use it if you run Claude Code as administrator.' `
        -Instead 'Or install Git for you alone, which needs no administrator''s approval, with winget install --exact --id Git.Git --source winget --scope user, then rerun install.ps1. Don''t if you run Claude Code as administrator: any program you run can change that copy.'
    $gitBash = Find-GitBash
}
if ($gitBash) {
    $currentText = ''
    if (Test-Path -LiteralPath $userSettings -PathType Leaf) {
        $currentText = Read-Utf8File $userSettings
    }
    $settings = $null
    if ($null -eq $currentText) {
        $settings = $null
    } elseif ($currentText.Trim().Length -eq 0) {
        $settings = New-Object PSObject
    } else {
        try {
            $settings = $currentText | ConvertFrom-Json @convertFromJsonOptions
        } catch {
            $settings = $null
        }
    }
    if ($settings -isnot [System.Management.Automation.PSCustomObject]) {
        Write-Warning "$userSettings isn't a JSON object saved as UTF-8, so Claude Code's shared settings weren't added to it"
    } elseif ($null -ne $settings.hooks -and $settings.hooks -isnot [System.Management.Automation.PSCustomObject]) {
        Write-Warning "The hooks in $userSettings aren't a JSON object, so Claude Code's shared settings weren't added to it"
    } else {
        $currentJson = ConvertTo-Json -InputObject $settings -Depth 100 -Compress
        $statusLineCommand = ConvertTo-BashCommand (Join-Path $dotfilesPath 'claude/statusline.sh')
        $notifyCommand = ConvertTo-BashCommand (Join-Path $dotfilesPath 'claude/notify.sh')

        if ($null -eq $settings.statusLine -or (Test-SharedScript $settings.statusLine.command 'statusline.sh')) {
            Set-JsonProperty $settings 'statusLine' ([pscustomobject]@{ type = 'command'; command = $statusLineCommand })
        }

        if ($null -eq $settings.hooks) {
            Set-JsonProperty $settings 'hooks' (New-Object PSObject)
        }
        $notificationHooks = New-Object System.Collections.Generic.List[object]
        if ($null -ne $settings.hooks.Notification) {
            foreach ($entry in @($settings.hooks.Notification)) {
                $shared = $false
                foreach ($hook in @($entry.hooks)) {
                    if ($null -ne $hook -and (Test-SharedScript $hook.command 'notify.sh')) {
                        $shared = $true
                    }
                }
                if (-not $shared) {
                    $notificationHooks.Add($entry)
                }
            }
        }
        $notificationHooks.Add([pscustomobject]@{ hooks = @([pscustomobject]@{ type = 'command'; command = $notifyCommand }) })
        Set-JsonProperty $settings.hooks 'Notification' $notificationHooks.ToArray()

        if ((ConvertTo-Json -InputObject $settings -Depth 100 -Compress) -ne $currentJson) {
            New-Item -ItemType Directory -Force -Path $claudeHome | Out-Null
            Write-Utf8NoBom $userSettings ((ConvertTo-Json -InputObject $settings -Depth 100) + "`n")
            Write-Output "Claude Code now uses the shared status line and notifications, through $userSettings"
        }
    }

    # Both scripts read Claude Code's JSON with jq. Without it, the status line shows only
    # "Claude Code", and notifications only ring the bell. So install it with winget when
    # it's missing, as install.sh does with apt or pacman. Programs started before now have
    # the PATH without it, and so do the programs they start, such as a new tab in a
    # terminal that's already open.
    if (-not (Find-Program jq)) {
        Install-WingetPackage -Id jqlang.jq -Name jq -For 'for Claude Code''s status line and notifications' `
            -Missing "so Claude Code's status line shows only 'Claude Code', and notifications only ring the bell" `
            -Done "$reopen so its status line and notifications find jq." -Test { Find-Program jq } -RetryOnOldWinget
    }
}
