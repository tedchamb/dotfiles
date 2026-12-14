#!/usr/bin/env bash

# Sets up Claude Code on this machine with the shared instructions and settings in claude/.
# The files Claude Code reads stay real files on each machine, so settings for one machine,
# and anything Claude Code writes there, stay out of this public repo.

set -e

DOTFILESPATH=${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}
# shellcheck source=lib/claude-homes.sh
source "$DOTFILESPATH/lib/claude-homes.sh"

# Claude Code reads the profile's CLAUDE.md in every project. It imports the shared
# instructions in claude/CLAUDE.md. (Claude Code also won't edit a CLAUDE.md that is a
# symlink.)
userInstructions="$claudeHome/CLAUDE.md"
importLine="@$DOTFILESPATH/claude/CLAUDE.md"
if ! grep -qxF "$importLine" "$userInstructions" 2>/dev/null; then
  # Import the shared instructions first, then keep what the file had. Claude Code strips
  # HTML comments before reading the file, so the comment costs no context. Writing
  # through `>` keeps the file's permissions.
  mkdir -p "$(dirname "$userInstructions")"
  newInstructions=$(mktemp)
  {
    echo "<!-- Shared instructions from the dotfiles repo. Add instructions for this machine below. -->"
    echo "$importLine"
    if [[ -s "$userInstructions" ]]; then
      echo
      cat "$userInstructions"
    fi
  } > "$newInstructions"
  cat "$newInstructions" > "$userInstructions"
  rm "$newInstructions"
  echo "Claude Code now reads the shared instructions in claude/CLAUDE.md, through $userInstructions"
fi

# Claude Code's settings have no way to include another file, so the shared ones are merged
# into the profile's settings.json, keeping the rest of it: the status line in
# claude/statusline.sh, unless this machine has a status line of its own, and the
# notification hook in claude/notify.sh. Permission rules stay each machine's own.
userSettings="$claudeHome/settings.json"
if ! command -v jq > /dev/null 2>&1; then
  echo "warning: jq isn't installed, so Claude Code's shared settings weren't added to $userSettings" >&2
elif [[ -s "$userSettings" ]] && ! jq -e 'type == "object"' "$userSettings" > /dev/null 2>&1; then
  echo "warning: $userSettings isn't a valid JSON object, so Claude Code's shared settings weren't added to it" >&2
else
  currentSettings='{}'
  if [[ -s "$userSettings" ]]; then
    currentSettings=$(cat "$userSettings")
  fi
  # A status line or hook command that ends with these paths is this repo's, perhaps from
  # an earlier checkout, and is replaced.
  newSettings=$(jq --arg statusLine "$DOTFILESPATH/claude/statusline.sh" --arg notify "$DOTFILESPATH/claude/notify.sh" '
    def ours($script): (. // "") | tostring | endswith("/claude/" + $script);
    (if .statusLine == null or (.statusLine.command | ours("statusline.sh"))
      then .statusLine = {type: "command", command: $statusLine}
      else . end)
    | .hooks.Notification = [
        ((.hooks.Notification // [])[] | select(any(.hooks[]?; .command | ours("notify.sh")) | not)),
        {hooks: [{type: "command", command: $notify}]}
      ]' <<< "$currentSettings")
  if [[ "$(jq -S . <<< "$newSettings")" != "$(jq -S . <<< "$currentSettings")" ]]; then
    mkdir -p "$(dirname "$userSettings")"
    printf '%s\n' "$newSettings" > "$userSettings.new"
    cat "$userSettings.new" > "$userSettings"
    rm "$userSettings.new"
    echo "Claude Code now uses the shared status line and notifications, through $userSettings"
  fi
fi
