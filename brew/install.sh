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

# New terminals need Homebrew on PATH. Homebrew's installer asks you to add this line to
# ~/.zprofile yourself; add it if a new terminal's login shell doesn't find brew.
if ! env -i HOME="$HOME" USER="${USER:-}" PATH=/usr/bin:/bin:/usr/sbin:/sbin zsh -l -c 'command -v brew' > /dev/null 2>&1 < /dev/null; then
  if [[ -s ~/.zprofile && -n "$(tail -c 1 ~/.zprofile)" ]]; then
    echo >> ~/.zprofile  # the last line has no newline
  fi
  echo "eval \"\$($brewCommand shellenv)\"" >> ~/.zprofile
  echo "Added Homebrew to PATH for new terminals, in ~/.zprofile"
fi

if "$brewCommand" bundle check --no-upgrade --file="$scriptDir/Brewfile" > /dev/null; then
  echo "Everything in brew/Brewfile is installed"
else
  "$brewCommand" bundle install --no-upgrade --file="$scriptDir/Brewfile"
fi
