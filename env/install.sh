#!/usr/bin/env bash

# Sourced by install.sh. Sets up environment variables: env/env.sh in this repo holds
# the ones for every machine, and ~/.config/dotfiles/env.local the ones for this
# machine only. ~/.profile sources env/env.sh, which sources env.local, and the
# PowerShell profile reads both files.

envPath="$DOTFILESPATH/env/env.sh"
envLocalPath="$HOME/.config/dotfiles/env.local"

loadEnvCommand="if [ -r '$envPath' ]; then . '$envPath'; fi"
if ! grep -qxF "$loadEnvCommand" ~/.profile; then
  if [[ -s ~/.profile && -n "$(tail -c 1 ~/.profile)" ]]; then
    echo >> ~/.profile  # the last line has no newline
  fi
  echo "$loadEnvCommand" >> ~/.profile
fi

# On Omarchy, uwsm sets up the desktop session's environment, and reads ~/.profile only when
# Hyprland starts from a login shell. Give the session the variables and DOTFILESPATH through
# a file in uwsm's env.d, so apps started from the launcher or a keybinding get them too, such
# as VS Code and Claude Code. They take effect from the next login.
if isOmarchy; then
  uwsmEnvPath="${XDG_CONFIG_HOME:-$HOME/.config}/uwsm/env.d/dotfiles"
  uwsmEnv="# Written by the dotfiles installer (env/install.sh); rerunning it rewrites this file.
export DOTFILESPATH='$DOTFILESPATH'
$loadEnvCommand"
  if [[ "$(cat "$uwsmEnvPath" 2> /dev/null)" != "$uwsmEnv" ]]; then
    mkdir -p "$(dirname "$uwsmEnvPath")"
    printf '%s\n' "$uwsmEnv" > "$uwsmEnvPath"
    echo "The desktop session gets the environment variables through $uwsmEnvPath, from your next login"
  fi
fi

if [[ ! -e "$envLocalPath" ]]; then
  mkdir -p "$(dirname "$envLocalPath")"
  cat > "$envLocalPath" <<'EOF'
# Environment variables for this machine only, kept out of the dotfiles repo, which
# is public. zsh (through ~/.profile) and the PowerShell profile both read this file,
# so use plain `export NAME=value` lines without $variables.
#
# export AzureSubscriptionId=
# export GOPROXY=
# export GONOSUMDB=
EOF
  echo "Created $envLocalPath for environment variables specific to this machine"
fi

# Earlier versions appended these settings to ~/.profile one by one. env/env.sh and
# env.local replace them. The Go proxy settings move to env.local, which keeps them out
# of this public repo, unless env.local sets them already; the empty ones just go.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=[^\$]*|GONOSUMDB=[^\$]*|GOPRIVATE=|GONOPROXY=)\$"
if grep -qE "$oldProfileLines" ~/.profile; then
  if grep -qE "^export AzureSubscriptionId=" ~/.profile && ! grep -qE "^export AzureSubscriptionId=." "$envLocalPath"; then
    echo "note: AzureSubscriptionId is no longer set in ~/.profile; set it in $envLocalPath" >&2
  fi
  for name in GOPROXY GONOSUMDB; do
    oldLine=$(grep -E "^export $name=[^\$]*\$" ~/.profile | tail -n 1)
    if [[ -n "$oldLine" ]] && ! grep -qE "^[[:space:]]*export[[:space:]]+$name=" "$envLocalPath"; then
      if [[ -s "$envLocalPath" && -n "$(tail -c 1 "$envLocalPath")" ]]; then
        echo >> "$envLocalPath"  # the last line has no newline
      fi
      printf '%s\n' "$oldLine" >> "$envLocalPath"
      echo "Moved $name from ~/.profile to $envLocalPath"
    fi
  done
  newProfile=$(mktemp)
  grep -vE "$oldProfileLines" ~/.profile > "$newProfile" || true
  cat "$newProfile" > ~/.profile
  rm "$newProfile"
  echo "Removed settings from ~/.profile that env/env.sh and $envLocalPath now hold"
fi
