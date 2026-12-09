#!/usr/bin/env bash

# Links ghostty/config.ghostty, the Ghostty settings for every machine, to
# ~/.config/ghostty/config.ghostty, where Ghostty reads it on macOS and Linux. It works
# before Ghostty is installed too; on macOS, brew/Brewfile installs it.
#
# If Ghostty already has settings of its own on this machine, this leaves them in effect,
# and says how to move them to ~/.config/ghostty/local.ghostty, which the shared config
# loads after its own settings.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
sharedConfig="$scriptDir/config.ghostty"
configDir="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty"
config="$configDir/config.ghostty"

# Whether a config file sets anything. Ghostty can create one with only comments in it.
hasSettings() {
  [[ -f "$1" ]] && grep -qvE '^[[:space:]]*(#|$)' "$1"
}

if [[ "$config" -ef "$sharedConfig" ]]; then
  echo "Ghostty already uses the shared config, through $config"
  exit 0
fi

# Ghostty reads both names, config before config.ghostty.
for ownConfig in "$config" "$configDir/config"; do
  if hasSettings "$ownConfig"; then
    echo "warning: Ghostty has settings of its own in $ownConfig, so it doesn't use the shared config; move them to $configDir/local.ghostty, remove $ownConfig, then rerun ./install.sh" >&2
    exit 0
  fi
done

mkdir -p "$configDir"
ln -sfn "$sharedConfig" "$config"
echo "Ghostty now uses the shared config in ghostty/config.ghostty, through $config"
