#!/usr/bin/env bash

pwshProfileDirectory="$HOME/.config/powershell"
pwshProfile="$pwshProfileDirectory/Microsoft.PowerShell_profile.ps1"

if [[ ! -L "$pwshProfile" && ! -e "$pwshProfile" ]]; then
  mkdir -p "$pwshProfileDirectory"
  ln -s "$DOTFILESPATH/pwsh/Microsoft.PowerShell_profile.ps1" "$pwshProfile"
fi
