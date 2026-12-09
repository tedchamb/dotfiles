#!/usr/bin/env bash

# Installs the packages in brew/Brewfile that are missing, on macOS. It doesn't upgrade
# the ones already installed; run `brew upgrade` for that.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)

if [[ "$(uname -s)" != Darwin ]]; then
  exit 0
fi

brewCommand=$(command -v brew || true)
for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [[ -z "$brewCommand" && -x "$candidate" ]]; then
    brewCommand=$candidate
  fi
done
if [[ -z "$brewCommand" ]]; then
  echo "Homebrew not found; skipping brew/Brewfile. Install Homebrew from https://brew.sh, then rerun ./install.sh"
  exit 0
fi

if "$brewCommand" bundle check --no-upgrade --file="$scriptDir/Brewfile" > /dev/null; then
  echo "Everything in brew/Brewfile is installed"
else
  "$brewCommand" bundle install --no-upgrade --file="$scriptDir/Brewfile"
fi
