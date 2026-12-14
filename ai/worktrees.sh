#!/usr/bin/env bash

# ai/install.sh sets up the folder. --check is read-only; only an explicit
# --admin can use sudo or open System Settings.
set -euo pipefail

if [[ "$(uname -s)" != Darwin ]]; then
  exit 0
fi

worktrees="$HOME/.ai-worktrees"
excluded() {
  tmutil isexcluded "$worktrees" | grep '^\[Excluded\]' > /dev/null
}

case "$#:${1:-}" in
  0:)
    # Protect the folder even before the user sets up the visible path.
    mkdir -p "$worktrees"
    if ! excluded; then
      if tmutil addexclusion "$worktrees" && excluded; then
        echo "Time Machine excludes $worktrees at the folder level, not in System Settings."
      else
        echo "warning: couldn't exclude $worktrees from Time Machine" >&2
      fi
    fi
    exit 0
    ;;
  1:--check) admin=false ;;
  1:--admin)
    admin=true
    if (( EUID == 0 )); then
      echo "Run the admin steps as yourself, without sudo. They ask for admin access when needed." >&2
      exit 1
    fi
    mkdir -p "$worktrees"
    ;;
  *)
    echo "usage: $0 [--check | --admin]" >&2
    exit 2
    ;;
esac

# Match the exact folder, not a similarly named folder or an inherited exclusion.
# On the startup disk macOS can include the Data volume prefix in the path.
listStatus() {
  jq -er --arg path "$worktrees" --arg relative "${1:-$worktrees}" '
    if type != "array" or any(.[]; type != "string") then error("unexpected exclusion list")
    elif any(.[] | rtrimstr("/"); . == $path or . == ("/System/Volumes/Data" + $path) or . == $relative)
    then "listed" else "missing" end' 2> /dev/null
}

timeMachineStatus() {
  local status
  # tmutil isexcluded alone also accepts a sticky exclusion, invisible in Options.
  if ! status=$(defaults read /Library/Preferences/com.apple.TimeMachine SkipPaths 2> /dev/null |
    plutil -convert json -o - - 2> /dev/null | listStatus) || [[ -z "$status" ]]; then
    echo "unverified (couldn't read Options)"
  elif [[ "$status" == listed ]] && ! excluded; then
    echo "listed, but Time Machine didn't confirm the exclusion"
  else
    echo "$status"
  fi
}

spotlightStatus() {
  local volume config status
  if ! volume=$(df -P "$worktrees" | awk 'NR == 2 { sub(/^.*% +/, ""); print }') || [[ "$volume" != /* ]]; then
    echo "unverified (couldn't find the volume)"
    return
  fi
  config="${volume%/}/.Spotlight-V100/VolumeConfiguration.plist"
  # Writing the plist doesn't tell Spotlight to stop indexing, and an empty
  # mdfind result doesn't prove a Privacy entry. Only read the list here.
  if ! status=$(
    if [[ "$admin" == false || -r "$config" ]]; then
      plutil -extract Exclusions json -o - "$config" 2> /dev/null
    else
      sudo /usr/bin/plutil -extract Exclusions json -o - "$config"
    fi | listStatus "${worktrees#"$volume"}"
  ) || [[ -z "$status" ]]; then
    echo "unverified (couldn't read Search Privacy)"
  else
    echo "$status"
  fi
}

folderPickerSteps() {
  echo "  Click +, press Command+Shift+G, and enter:"
  echo "    $worktrees"
  echo "  Press Return, select the folder, then click Done."
}

warnAndExit() {
  echo
  echo "========================================================================"
  echo "!!! WARNING: Check ~/.ai-worktrees in System Settings !!!"
  echo "  Time Machine > Options: $1"
  echo "  Spotlight > Search Privacy: $2"
  if [[ "$admin" == true ]]; then
    echo
    echo "To finish manually without giving your terminal Full Disk Access:"
    if [[ "$1" != listed ]]; then
      echo "  System Settings > General > Time Machine > Options (Exclude from Backups)"
    fi
    if [[ "$2" != listed ]]; then
      echo "  System Settings > Spotlight > Search Privacy (or Spotlight Privacy)"
    fi
    echo "In each list above, add the folder only if it's missing:"
    folderPickerSteps
    echo
    echo "If macOS requires Full Disk Access for the command, you can optionally:"
    echo "  Open System Settings > Privacy & Security > Full Disk Access."
    echo "  Enable the app running your terminal (use + if needed), then quit and reopen it."
    echo "To retry:"
  else
    echo "Run this in a terminal to verify protected settings and fix missing entries:"
  fi
  echo "  dotfiles update --admin"
  echo "  or, from the dotfiles repo: ./admin.sh"
  echo "========================================================================"
  exit 1
} >&2

[[ -d "$worktrees" ]] || warnAndExit "folder missing" "folder missing"
command -v jq > /dev/null || warnAndExit "unverified (install jq)" "unverified (install jq)"

timeMachine=$(timeMachineStatus)
if [[ "$admin" == true && "$timeMachine" != listed ]]; then
  echo "Adding $worktrees to Time Machine > Options (requires admin access and Full Disk Access)."
  if ! sudo /usr/bin/tmutil addexclusion -p "$worktrees"; then
    warnAndExit "couldn't add the fixed path" "not checked"
  fi
  timeMachine=$(timeMachineStatus)
fi

if [[ "$admin" == true ]]; then echo "Checking Spotlight Search Privacy (may require admin access)."; fi
spotlight=$(spotlightStatus)
if [[ "$admin" == true && "$spotlight" == missing ]]; then
  echo "In Spotlight > Search Privacy (or Spotlight Privacy), add the folder:"
  folderPickerSteps
  open 'x-apple.systempreferences:com.apple.Spotlight-Settings.extension' ||
    echo "Couldn't open Spotlight settings. Open System Settings > Spotlight manually." >&2
  if ! read -r -p "Press Return after closing the privacy list to verify it. "; then
    warnAndExit "$timeMachine" "setup wasn't confirmed"
  fi
  spotlight=$(spotlightStatus)
fi

if [[ "$timeMachine" != listed || "$spotlight" != listed ]]; then
  warnAndExit "$timeMachine" "$spotlight"
fi
echo "System Settings lists $worktrees in both Time Machine Options and Spotlight Search Privacy."
