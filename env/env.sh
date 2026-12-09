# shellcheck shell=sh
# Environment variables for every machine. ~/.profile sources this file, so zsh gets
# them; the PowerShell profile reads it too. Use plain `export NAME=value` lines
# without $variables, so PowerShell can read them.

export GOPROXY='https://goproxy.githubapp.com/mod,https://proxy.golang.org/,direct'
export GOPRIVATE=
export GONOPROXY=
export GONOSUMDB='github.com/github/*'

# Variables for this machine only, such as Azure subscription IDs, go in env.local,
# which is outside this public repo.
if [ -r "$HOME/.config/dotfiles/env.local" ]; then
  # shellcheck source=/dev/null
  . "$HOME/.config/dotfiles/env.local"
fi
