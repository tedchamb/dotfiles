#!/usr/bin/env pwsh

# Environment variables shared with zsh: env/env.sh in the dotfiles repo, then this
# machine's ~/.config/dotfiles/env.local. Both hold plain `export NAME=value` lines.
& {
    param([string]$profilePath)

    # This profile is a symlink into the dotfiles repo, or on Windows, PowerShell's own
    # profile runs it from there (pwsh/install.ps1); find the repo through it.
    $profileTarget = (Get-Item -LiteralPath $profilePath).LinkTarget
    if (-not $profileTarget) {
        $profileTarget = $profilePath
    } elseif (-not [System.IO.Path]::IsPathRooted($profileTarget)) {
        $profileTarget = Join-Path (Split-Path -Parent $profilePath) $profileTarget
    }
    $dotfilesPath = Split-Path -Parent (Split-Path -Parent $profileTarget)
    # zsh gets DOTFILESPATH from ~/.profile, which PowerShell doesn't read.
    if (-not $env:DOTFILESPATH) {
        $env:DOTFILESPATH = $dotfilesPath
    }

    foreach ($envFile in (Join-Path $dotfilesPath 'env/env.sh'), (Join-Path $HOME '.config/dotfiles/env.local')) {
        if (-not (Test-Path -LiteralPath $envFile -PathType Leaf)) {
            continue
        }
        foreach ($line in Get-Content -LiteralPath $envFile) {
            if ($line -match '^\s*export\s+([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
                $name = $Matches[1]
                $value = $Matches[2].Trim() -replace "^'(.*)'$", '$1' -replace '^"(.*)"$', '$1'
                [System.Environment]::SetEnvironmentVariable($name, $value)
            }
        }
    }
} $PSCommandPath

# Commands installed for this user, such as logfmtpp, go in ~/.local/bin, as in zsh.
& {
    $localBin = Join-Path $HOME '.local/bin'
    $pathSeparator = [System.IO.Path]::PathSeparator
    if (($env:PATH -split $pathSeparator) -notcontains $localBin) {
        $env:PATH = $env:PATH + $pathSeparator + $localBin
    }
}

# dotfiles: go to the dotfiles repo. dotfiles doctor: check this machine's setup (doctor.sh).
# dotfiles update: pull the repo, rerun ./install.sh, and run the doctor (update.sh). On
# Windows: pull the repo and rerun install.ps1 (update.ps1).
function global:dotfiles {
    # Splatted, @rest passes each of the other arguments on its own, and none if there are
    # none. Written as @(...), they'd reach a PowerShell script such as update.ps1 as one
    # argument, an array, even an empty one.
    $rest = @($args | Select-Object -Skip 1)
    if ($args.Count -eq 0) {
        Set-Location -LiteralPath $env:DOTFILESPATH
    } elseif ($IsWindows -and $args[0] -eq 'doctor') {
        # The bash scripts set up macOS, Linux and WSL, and Windows would open them in another
        # app. install.ps1 sets up Windows; it has no doctor yet.
        Write-Error "dotfiles doctor isn't on Windows yet. To set up anything that's missing, run: dotfiles update"
    } elseif ($args[0] -eq 'doctor') {
        & (Join-Path $env:DOTFILESPATH 'doctor.sh') @rest
    } elseif ($IsWindows -and $args[0] -eq 'update') {
        & (Join-Path $env:DOTFILESPATH 'update.ps1') @rest
    } elseif ($args[0] -eq 'update') {
        & (Join-Path $env:DOTFILESPATH 'update.sh') @rest
    } elseif ($IsWindows) {
        # update.ps1 takes no options, and the doctor isn't on Windows yet.
        Write-Error 'usage: dotfiles [update]'
    } else {
        Write-Error 'usage: dotfiles [doctor | update [--admin | --full]]'
    }
}

# Ctrl+X Ctrl+A: replace what you typed with a command that does it, written by Claude Code
# (ai/ai-command), as in zsh. Check it, then press Enter to run it; this doesn't run it.
# ai/ai-command is a bash script, which PowerShell can't run on Windows, so not there yet.
if ($env:DOTFILESPATH -and -not $IsWindows -and (Get-Command Set-PSReadLineKeyHandler -ErrorAction Ignore)) {
    Set-PSReadLineKeyHandler -Chord 'Ctrl+x,Ctrl+a' -BriefDescription AiCommand -Description 'Replace what you typed with a command written by Claude Code' -ScriptBlock {
        $line = $null
        $cursor = $null
        [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
        if ([string]::IsNullOrWhiteSpace($line)) {
            [Microsoft.PowerShell.PSConsoleReadLine]::Ding()
            return
        }
        $result = & (Join-Path $env:DOTFILESPATH 'ai/ai-command') --shell pwsh $line 2>&1
        if ($LASTEXITCODE -eq 0 -and $result) {
            [Microsoft.PowerShell.PSConsoleReadLine]::Replace(0, $line.Length, ($result -join "`n"))
        } else {
            # Show why above the prompt, and keep what was typed.
            [Console]::WriteLine()
            [Console]::WriteLine(($result -join "`n"))
            [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
        }
    }
}

# zoxide (zoxide/install.sh): `z dot` changes to the directory you've used most that matches
# "dot", as in zsh.
if (Get-Command zoxide -CommandType Application -ErrorAction Ignore) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# mise (mise/install.sh): each project's pinned Node.js, Python or Ruby version, as in zsh.
if (Get-Command mise -CommandType Application -ErrorAction Ignore) {
    Invoke-Expression (& { (mise activate pwsh | Out-String) })
}

$cheatSheet = ""
if ($env:CODESPACES -eq 'true') {
    # Start-Actions
    function global:sa {
        zsh -c "unset SKYRISEV3 && $env:ACTIONS_CODESPACES_PATH/script/server --scenario actions-larger-runners-e2e"
    }

    # New Codespace Setup
    function global:ncs {
        if (-not (Test-Path "$env:SKYRISE_PATH/../bin" -PathType Container)) {
            src
            b
        }
        if ($LastExitCode -eq 0) {
            zsh -c "cd '$env:GITHUB_PATH' && gh medic"
            if ($LastExitCode -eq 0) {
                zsh -c "unset SKYRISEV3 && cd '$env:SKYRISE_PATH' && script/setup-codespaces-runner.ps1"
                if ($LastExitCode -eq 0) {
                    zsh -c "cd '$env:LAUNCH_PATH' && script/setup --force"
                    if ($LastExitCode -eq 0) {
                        sa
                    }
                }
            }
        }
    }

    # runner job agent logs
    function global:rjl {
        kubectl logs $(kubectl get pods -o name | grep 'pod/runner-job-agent-') --follow
    }

    # runner api server logs
    function global:ral {
        kubectl logs $(kubectl get pods -o name | grep 'pod/runner-api-server-') --follow
    }

    # faults in the host to Actions and Runner services
    # https://github.com/github/actions-dotnet/blob/main/script/autopath/faultInOrg
    function global:fig { faultInOrg github }
    function global:fia { faultInOrg actions }
    
    # Rerun dotfiles install
    function global:di { 
        zsh -c "cd '$env:DOTFILESPATH' && git pull && ./install.sh"
    }

    # run L2s in parallel
    function global:l2p {
        run_tests_parallel.ps1 "$env:BINARIESDIR/Runner.Service/Debug" 'GitHub.Actions.Runner.Service.L2.Tests.dll' '' "$env:BUILDDIR/Runner/Runner.L2.runsettings" 'Priority=1' '' "$env:BUILDDIR/../temp/L2"
    }

    # deploy runner
    function global:depr {
        deploy runner -useexistingdatabases
    }

    # build, deploy runner
    function global:bdr {
        b
        if ($LastExitCode -eq 0) {
            depr
        }
    }

    # pull, build, deploy runner
    function global:pbdr {
        git pull
        if ($LastExitCode -eq 0) {
            bdr
        }
    }

    $cheatSheet += "
bdr     build, deploy runner
depr    deploy runner
di      dotfiles install latest
fia     faultInOrg actions
fig     faultInOrg github
l2p     run L2s in parallel
ncs     new codespace setup
pbdr    pull, build, deploy runner
ral     runner api server logs
rjl     runner job agent logs
sa      start actions
"
}

    $cheatSheet += "
k       kubectl
brl0    build and run l0
brl1    build and run l1"

# kubectl
function global:k {
    kubectl $args
}

# Build Run L0s
function global:brl0 {
    b
    if ($LastExitCode -eq 0) {
        l0
    }
}

# Build Run L1s
function global:brl1 {
    b
    if ($LastExitCode -eq 0) {
        l1
    }
}

function global:cheat {
    write-host $cheatSheet
}
