#!/usr/bin/env pwsh

# Links each skill in this folder, skills/<name>/SKILL.md, into the personal skills folders of
# Claude Code (~/.claude/skills) and GitHub Copilot CLI (~/.copilot/skills) on Windows, as
# skills/install.sh does on macOS and Linux. The links are directory junctions, which Windows
# lets any user make, without Developer Mode or admin rights. Rerunning it links new skills,
# and removes the links to skills that are no longer here. A skill of the machine's own with
# the same name as a shared one is left in place. Runs in PowerShell 7 and in Windows
# PowerShell 5.1.

$ErrorActionPreference = 'Stop'

$skillsSource = (Resolve-Path -LiteralPath $PSScriptRoot).Path
$claudeHome = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }
$copilotHome = if ($env:COPILOT_HOME) { $env:COPILOT_HOME } else { Join-Path $HOME '.copilot' }

# The full path a junction or symbolic link points to, or $null if the path isn't one.
function Get-LinkTarget([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Ignore
    if ($null -eq $item -or ($item.LinkType -ne 'Junction' -and $item.LinkType -ne 'SymbolicLink')) {
        return $null
    }
    $target = @($item.Target)[0]
    if (-not $target) {
        return $null
    }
    if (-not [System.IO.Path]::IsPathRooted($target)) {
        $target = Join-Path (Split-Path -Parent $Path) $target
    }
    return [System.IO.Path]::GetFullPath($target).TrimEnd('\')
}

function Test-SamePath([string]$A, [string]$B) {
    return [string]::Equals($A.TrimEnd('\'), $B.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)
}

function Install-SkillLinks([string]$Agent, [string]$SkillsDir) {
    New-Item -ItemType Directory -Force -Path $SkillsDir | Out-Null
    foreach ($entry in @(Get-ChildItem -LiteralPath $SkillsDir -Force)) {
        $target = Get-LinkTarget $entry.FullName
        if ($target -and $target.StartsWith("$skillsSource\", [System.StringComparison]::OrdinalIgnoreCase) -and
            -not (Test-Path -LiteralPath $target)) {
            # Deletes the junction itself; its target is already gone.
            [System.IO.Directory]::Delete($entry.FullName)
            Write-Output "Removed $($entry.FullName), since its skill is no longer in skills/"
        }
    }
    $linked = @()
    foreach ($skill in @(Get-ChildItem -LiteralPath $skillsSource -Directory)) {
        if (-not (Test-Path -LiteralPath (Join-Path $skill.FullName 'SKILL.md') -PathType Leaf)) {
            continue
        }
        $link = Join-Path $SkillsDir $skill.Name
        $target = Get-LinkTarget $link
        if ($target -and (Test-SamePath $target $skill.FullName)) {
            $linked += $skill.Name
        } elseif ($null -ne (Get-Item -LiteralPath $link -Force -ErrorAction Ignore)) {
            Write-Warning "$Agent keeps its own $($skill.Name) skill, at $link"
        } else {
            New-Item -ItemType Junction -Path $link -Target $skill.FullName | Out-Null
            $linked += $skill.Name
        }
    }
    Write-Output "$Agent has the shared skills: $($linked -join ' ')"
}

Install-SkillLinks 'Claude Code' (Join-Path $claudeHome 'skills')
Install-SkillLinks 'Copilot CLI' (Join-Path $copilotHome 'skills')
