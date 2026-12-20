# Dot-sourced by the Windows installers that need a program: claude/install.ps1 and
# pwsh/install.ps1. Installs it with winget when it's missing, as lib/system-packages.sh does
# with apt or pacman on Linux. Runs in PowerShell 7 and in Windows PowerShell 5.1.

# A terminal opened before a program was installed, as this one is right after winget
# installs it, doesn't have the program's folder on PATH. This adds the folders Windows gives
# new programs to this one's PATH, after the ones it has. The PATH stays that way for the rest
# of the installer, which may run the program.
function Add-NewProgramPath {
    $folders = @($env:Path -split ';' | Where-Object { $_ })
    foreach ($scope in 'Machine', 'User') {
        foreach ($folder in ([Environment]::GetEnvironmentVariable('Path', $scope) -split ';')) {
            if ($folder -and $folders -notcontains $folder) {
                $folders += $folder
            }
        }
    }
    $env:Path = $folders -join ';'
}

# The program on PATH, or $null. When it isn't found, this looks again with the folders new
# programs get.
function Find-Program([string]$Name) {
    $program = Get-Command $Name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if ($program) {
        return $program
    }
    Add-NewProgramPath
    return Get-Command $Name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
}

# Installs a winget package, then says whether it worked. $Name is what it installs, such as
# 'Git for Windows', and $For what it's for; $Missing says what doesn't work without it, as a
# clause that starts with "so"; $Done says what to do once it's installed; and $Test is true
# once it's installed. $OnPath says what to do when it's installed but $Test doesn't find it,
# and $Instead, a sentence that starts with "Or", another way to install it when winget fails.
# -RetryOnOldWinget is for a package winget can upgrade without asking anything, such as jq:
# a winget too old for --no-upgrade runs again without it.
#
# Call it as a statement of its own, not in an expression or a pipeline, so winget writes
# straight to the terminal, where it may ask you to accept its terms. A winget that fails,
# or can't start, gets a warning, and the setup goes on.
function Install-WingetPackage([string]$Id, [string]$Name, [string]$For, [string]$Missing, [string]$Done, [scriptblock]$Test,
    [string]$OnPath = 'Add the folder it''s in to your PATH, then rerun install.ps1.', [string]$Instead, [switch]$RetryOnOldWinget) {
    # winget's exit code is checked here, even if a profile asks PowerShell 7 to stop on it,
    # and in Windows PowerShell 5.1 what it writes to stderr, when that's redirected, is only
    # shown. A winget that can't start still throws.
    $PSNativeCommandUseErrorActionPreference = $false
    $ErrorActionPreference = 'Continue'
    # The winget program, not an alias or function of that name in this session
    $winget = Find-Program winget
    if (-not $winget) {
        Write-Warning "$Name isn't installed, $Missing. There's no winget to install it with: install App Installer, which has winget, from the Microsoft Store and rerun install.ps1, or install $Name another way."
        return
    }
    Write-Output "Installing $Name with winget, $For"
    if (-not $Instead) {
        $Instead = "Or install $Name another way."
    }
    $failure = $null
    $advice = $null
    $installedAlready = $false
    try {
        # Without --no-upgrade, winget would upgrade a copy that's installed but that $Test
        # doesn't find, which may ask for an administrator's approval on every rerun.
        & $winget.Source install --exact --id $Id --source winget --no-upgrade
        $code = '0x{0:X8}' -f $LASTEXITCODE
        # APPINSTALLER_CLI_ERROR_INVALID_CL_ARGUMENTS, from a winget older than --no-upgrade
        if ($code -eq '0x8A150002' -and $RetryOnOldWinget) {
            & $winget.Source install --exact --id $Id --source winget
            $code = '0x{0:X8}' -f $LASTEXITCODE
        }
        if ($code -eq '0x8A150061' -or $code -eq '0x8A15002B') {
            # APPINSTALLER_CLI_ERROR_PACKAGE_ALREADY_INSTALLED, or without --no-upgrade,
            # APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE
            $installedAlready = $true
        } elseif ($code -eq '0x8A150002') {
            $failure = "exit code $code, an option it doesn't know"
            $advice = 'Update App Installer, which has winget, from the Microsoft Store, then rerun install.ps1.'
        } elseif ($code -ne '0x00000000') {
            $failure = "exit code $code"
            $advice = "If you declined winget's terms or an approval prompt, rerun install.ps1 and accept them; otherwise fix what winget reported and rerun it."
        }
    } catch {
        $failure = "it couldn't start: $($_.Exception.GetBaseException().Message.TrimEnd('.'))"
        $advice = 'Fix that and rerun install.ps1.'
    }
    if (& $Test) {
        Write-Output "Installed $Name. $Done"
    } elseif ($installedAlready) {
        Write-Warning "$Name is already installed, but it isn't on PATH, $Missing. $OnPath"
    } elseif ($failure) {
        Write-Warning "winget couldn't install $Name ($failure), $Missing. $advice $Instead"
    } else {
        # $Test looks with Find-Program, which has already looked in the PATH new programs get
        Write-Warning "winget installed $Name, but it isn't on PATH, $Missing. $OnPath"
    }
}
