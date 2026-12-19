#!/usr/bin/env pwsh

# Sets up Claude Code on Windows with the shared instructions and settings in claude/, as
# claude/install.sh does on macOS and Linux. The files Claude Code reads stay real files on
# each machine, so settings for one machine, and anything Claude Code writes there, stay out
# of this public repo. Runs in PowerShell 7 and in Windows PowerShell 5.1.

$ErrorActionPreference = 'Stop'
# A winget that fails sets $LASTEXITCODE, which this checks, even if a profile asks
# PowerShell 7 to stop on it.
$PSNativeCommandUseErrorActionPreference = $false

$dotfilesPath = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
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
# Git Bash as Claude Code does: CLAUDE_CODE_GIT_BASH_PATH, or else next to git.exe.
function Find-GitBash {
    if ($env:CLAUDE_CODE_GIT_BASH_PATH -and (Test-Path -LiteralPath $env:CLAUDE_CODE_GIT_BASH_PATH -PathType Leaf)) {
        return $env:CLAUDE_CODE_GIT_BASH_PATH
    }
    $git = Get-Command git.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if (-not $git) {
        return $null
    }
    # git.exe is in Git's cmd or bin folder, or in mingw64\bin; bash.exe is in its bin folder.
    $gitFolder = Split-Path -Parent $git.Source
    foreach ($candidate in (Join-Path $gitFolder 'bash.exe'), (Join-Path $gitFolder '..\bin\bash.exe'), (Join-Path $gitFolder '..\..\bin\bash.exe')) {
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

# Whether jq is on PATH. A terminal opened before jq was installed, as this one is right
# after winget installs it, doesn't have jq's folder on its PATH. So when jq isn't found,
# this adds the folders Windows gives new processes to this one's PATH, and looks again.
function Find-Jq {
    if (Get-Command jq -CommandType Application -ErrorAction Ignore) {
        return $true
    }
    $folders = @($env:Path -split ';' | Where-Object { $_ })
    foreach ($scope in 'Machine', 'User') {
        foreach ($folder in ([Environment]::GetEnvironmentVariable('Path', $scope) -split ';')) {
            if ($folder -and $folders -notcontains $folder) {
                $folders += $folder
            }
        }
    }
    $env:Path = $folders -join ';'
    return [bool](Get-Command jq -CommandType Application -ErrorAction Ignore)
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
$gitBash = Find-GitBash
if (-not $gitBash) {
    Write-Warning "Git Bash isn't installed, so Claude Code's shared status line and notifications weren't added to $userSettings. Install Git for Windows (winget install Git.Git), then rerun install.ps1."
} else {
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
    # it's missing, as install.sh does with apt or pacman.
    if (-not (Find-Jq)) {
        $withoutJq = "so Claude Code's status line shows only 'Claude Code', and notifications only ring the bell"
        # The winget program, not an alias or function of that name in this session
        $winget = Get-Command winget -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if (-not $winget) {
            Write-Warning "jq isn't installed, $withoutJq. There's no winget to install it with: install App Installer, which has winget, from the Microsoft Store and rerun install.ps1, or install jq another way."
        } else {
            Write-Output "Installing jq with winget, for Claude Code's status line and notifications"
            # A winget that fails, or can't start, gets a warning, and the setup goes on.
            try {
                & $winget.Source install --exact --id jqlang.jq --source winget
                $wingetFailure = if ($LASTEXITCODE) { 'exit code 0x{0:X8}' -f $LASTEXITCODE }
            } catch {
                $wingetFailure = "it couldn't start: $($_.Exception.GetBaseException().Message.TrimEnd('.'))"
            }
            if (Find-Jq) {
                # Programs started before now have the PATH without jq, and so do the
                # programs they start, such as a new tab in a terminal that's already open.
                Write-Output 'Installed jq. Close and reopen the app Claude Code runs in, such as Windows Terminal, VS Code or the Claude app, so its status line and notifications find jq.'
            } elseif ($wingetFailure) {
                Write-Warning "winget couldn't install jq ($wingetFailure), $withoutJq. Fix that and rerun install.ps1, or install jq another way."
            } else {
                # Find-Jq has already looked in the PATH new programs get.
                Write-Warning "winget installed jq, but it isn't on PATH, $withoutJq. Add the folder winget put jq.exe in to your PATH, then rerun install.ps1."
            }
        }
    }
}
