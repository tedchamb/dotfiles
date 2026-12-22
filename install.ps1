#!/usr/bin/env pwsh

# Sets up Windows, without WSL. On macOS, Linux and WSL, run ./install.sh instead.
#
# For now it sets up Claude Code and PowerShell 7: the shared instructions, settings and
# skills, the PowerShell profile, and ~/.config/dotfiles/env.local, which the profile reads.
# It installs the tools those need with winget when they're missing: Git for Windows,
# PowerShell 7 and jq. It doesn't set up git yet.
#
# In PowerShell 7, run .\install.ps1. In Windows PowerShell 5.1, which doesn't run scripts by
# default, run: powershell -ExecutionPolicy Bypass -File .\install.ps1

$ErrorActionPreference = 'Stop'

if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') {
    Write-Error 'install.ps1 sets up Windows. On macOS, Linux and WSL, run ./install.sh instead.'
    exit 1
}

# Claude Code and PowerShell run this repo's scripts as you, so no one else on this PC may
# be able to change them. A clone in a folder such as C:\dotfiles or C:\Users\Public gets
# that folder's permissions, which let other users change it; one in your user folder, such
# as $HOME\.dotfiles, is yours alone. So warn when the clone has another owner, or anyone
# but you, SYSTEM, Administrators, CREATOR OWNER and TrustedInstaller can write to it.
$me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$owners = $me, 'S-1-5-18', 'S-1-5-32-544'
$writers = $owners + 'S-1-3-0', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'
$writeRights = [int]([System.Security.AccessControl.FileSystemRights]'WriteData, AppendData, Delete, ChangePermissions, TakeOwnership') -bor 0x40000000 -bor 0x10000000  # and generic write and all
$acl = Get-Acl -LiteralPath $PSScriptRoot
$others = @()
$owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier])
if ($owners -notcontains $owner.Value) {
    $others += $owner
}
foreach ($rule in $acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])) {
    if ($rule.AccessControlType -eq 'Allow' -and $writers -notcontains $rule.IdentityReference.Value -and
        ([int]$rule.FileSystemRights -band $writeRights)) {
        $others += $rule.IdentityReference
    }
}
if ($others.Count -gt 0) {
    $names = foreach ($sid in $others) {
        try { $sid.Translate([System.Security.Principal.NTAccount]).Value } catch { $sid.Value }
    }
    $names = $names | Select-Object -Unique
    Write-Warning "Others can change $PSScriptRoot, whose scripts Claude Code and PowerShell run as you: $($names -join ', '). Move it into your user folder, such as $HOME\.dotfiles, or take away their access."
}

& (Join-Path $PSScriptRoot 'claude\install.ps1')
& (Join-Path $PSScriptRoot 'skills\install.ps1')
& (Join-Path $PSScriptRoot 'env\install.ps1')
& (Join-Path $PSScriptRoot 'pwsh\install.ps1')
