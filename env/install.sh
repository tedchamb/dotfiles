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

if [[ ! -e "$envLocalPath" ]]; then
  mkdir -p "$(dirname "$envLocalPath")"
  cat > "$envLocalPath" <<'EOF'
# Environment variables for this machine only, kept out of the dotfiles repo, which
# is public. zsh (through ~/.profile) and the PowerShell profile both read this file,
# so use plain `export NAME=value` lines without $variables.
#
# export AzureSubscriptionId=
# export NetworkSubscriptionId=
# export L3_VnetInjectionNetworkServiceTests_RunnerGroupId=
# export AZUREREGION=
EOF
  echo "Created $envLocalPath for environment variables specific to this machine"
fi

# Earlier versions appended these settings to ~/.profile one by one. env/env.sh and
# env.local replace them.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=https://goproxy\\.githubapp\\.com/mod,https://proxy\\.golang\\.org/,direct|GOPRIVATE=|GONOPROXY=|GONOSUMDB=github\\.com/github/\\*)\$"
if grep -qE "$oldProfileLines" ~/.profile; then
  if grep -qE "^export AzureSubscriptionId=" ~/.profile && ! grep -qE "^export AzureSubscriptionId=." "$envLocalPath"; then
    echo "note: AzureSubscriptionId is no longer set in ~/.profile; set it in $envLocalPath" >&2
  fi
  newProfile=$(mktemp)
  grep -vE "$oldProfileLines" ~/.profile > "$newProfile" || true
  cat "$newProfile" > ~/.profile
  rm "$newProfile"
  echo "Removed settings from ~/.profile that env/env.sh and $envLocalPath now hold"
fi
