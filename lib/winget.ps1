# Dot-sourced by the Windows installers that need a program: claude/install.ps1 and
# pwsh/install.ps1. Installs it with winget when it's missing, as lib/system-packages.sh does
# with apt or pacman on Linux. Runs in PowerShell 7 and in Windows PowerShell 5.1.

# The program on PATH, or $null. A terminal opened before the program was installed, as
# this one is right after winget installs it, doesn't have its folder on PATH. So when the
# program isn't found, this adds the folders Windows gives new programs to this one's PATH,
# after the ones it has, and looks again. The PATH stays that way, so the terminal that ran
# the installer can run the program too.
function Find-Program([string]$Name) {
    $program = Get-Command $Name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if ($program) {
        return $program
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
    return Get-Command $Name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
}

# Installs a winget package, then says whether it worked. $Name is what it installs, such as
# 'Git for Windows', and $For what it's for; $Missing says what doesn't work without it, as a
# clause that starts with "so"; $Done says what to do once it's installed; and $Test is true
# once it's installed.
#
# Call it as a statement of its own, not in an expression or a pipeline, so winget writes
# straight to the terminal, where it may ask you to accept its terms. A winget that fails,
# or can't start, gets a warning, and the setup goes on.
function Install-WingetPackage([string]$Id, [string]$Name, [string]$For, [string]$Missing, [string]$Done, [scriptblock]$Test) {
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
    $failure = $null
    try {
        & $winget.Source install --exact --id $Id --source winget
        if ($LASTEXITCODE) {
            $failure = 'exit code 0x{0:X8}' -f $LASTEXITCODE
        }
    } catch {
        $failure = "it couldn't start: $($_.Exception.GetBaseException().Message.TrimEnd('.'))"
    }
    if (& $Test) {
        Write-Output "Installed $Name. $Done"
    } elseif ($failure) {
        Write-Warning "winget couldn't install $Name ($failure), $Missing. Fix that and rerun install.ps1, or install $Name another way."
    } else {
        # $Test looks with Find-Program, which has already looked in the PATH new programs get
        Write-Warning "winget installed $Name, but it isn't on PATH, $Missing. Add the folder winget put it in to your PATH, then rerun install.ps1."
    }
}
