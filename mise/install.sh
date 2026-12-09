#!/usr/bin/env bash

# Installs mise (https://github.com/jdx/mise), which zsh/zshrc.symlink and the PowerShell
# profile activate, so each project gets the Node.js, Python or Ruby version it pins. Links the
# shared settings, mise/dotfiles.toml, into mise's global config.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) asset=mise-@TAG@-macos-arm64.tar.gz ;;
  Darwin/x86_64) asset=mise-@TAG@-macos-x64.tar.gz ;;
  # Static builds, so they run on older Linux releases too, such as in Codespaces.
  Linux/x86_64) asset=mise-@TAG@-linux-x64-musl.tar.gz ;;
  Linux/aarch64) asset=mise-@TAG@-linux-arm64-musl.tar.gz ;;
  *) asset= ;;
esac

installGitHubRelease jdx/mise mise "$asset" "$scriptDir/bin"

# A file in conf.d, rather than config.toml itself, so that `mise use --global` and
# `mise settings set` still write to this machine's own ~/.config/mise/config.toml.
confDir="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d"
link="$confDir/dotfiles.toml"
if [[ -e "$link" && ! -L "$link" ]]; then
  echo "warning: $link isn't a link, so it's left alone; remove it, then rerun ./install.sh" >&2
elif [[ "$(readlink "$link" 2> /dev/null)" != "$scriptDir/dotfiles.toml" ]]; then
  mkdir -p "$confDir"
  ln -sfn "$scriptDir/dotfiles.toml" "$link"
fi
