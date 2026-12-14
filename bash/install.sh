#!/usr/bin/env bash

# Sourced by install.sh on Omarchy, which keeps bash as the login shell instead of switching
# to zsh: Omarchy's aliases, functions, prompt and Claude account switching are all set up in
# bash. Adds a line to ~/.bashrc, after Omarchy's own setup, that sources the shared settings
# in bash/dotfiles.bash.

bashrcPath="$HOME/.bashrc"
loadBashrcCommand="source '$DOTFILESPATH/bash/dotfiles.bash'"
if ! grep -qxF "$loadBashrcCommand" "$bashrcPath" 2>/dev/null; then
  if [[ -s "$bashrcPath" && -n "$(tail -c 1 "$bashrcPath")" ]]; then
    echo >> "$bashrcPath"  # the last line has no newline
  fi
  {
    echo
    echo "# Shared settings from the dotfiles repo (bash/install.sh)"
    echo "$loadBashrcCommand"
  } >> "$bashrcPath"
  echo "bash now loads the shared settings in bash/dotfiles.bash, through $bashrcPath"
fi
