# shellcheck shell=sh
# Environment variables for every machine. ~/.profile sources this file, so zsh gets
# them; the PowerShell profile reads it too. Use plain `export NAME=value` lines
# without $variables, so PowerShell can read them.

# This repo is public, so values that are internal or for this machine only, such as
# Go proxy settings or Azure subscription IDs, go in env.local, which is outside it.
if [ -r "$HOME/.config/dotfiles/env.local" ]; then
  # shellcheck source=/dev/null
  . "$HOME/.config/dotfiles/env.local"
fi
