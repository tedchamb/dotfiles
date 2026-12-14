#!/usr/bin/env bash

# Installs mise (https://github.com/jdx/mise), which zsh/zshrc.symlink and the PowerShell
# profile activate, so each project gets the Node.js, Python or Ruby version it pins. Links the
# shared settings, mise/dotfiles.toml, into mise's global config, and installs the search tools
# in mise/search-tools.toml and the default Node.js, Python and uv in mise/tools.toml.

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

# Files in conf.d, rather than config.toml itself, so that `mise use --global` and
# `mise settings set` still write to this machine's own ~/.config/mise/config.toml.
confDir="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d"
# linkConfig <file in mise/> <name in conf.d>
linkConfig() {
  local link="$confDir/$2"
  if [[ -e "$link" && ! -L "$link" ]]; then
    echo "warning: $link isn't a link, so it's left alone; remove it, then rerun ./install.sh" >&2
  elif [[ "$(readlink "$link" 2> /dev/null)" != "$scriptDir/$1" ]]; then
    mkdir -p "$confDir"
    ln -sfn "$scriptDir/$1" "$link"
  fi
}
linkConfig dotfiles.toml dotfiles.toml

misePath=$(command -v mise || echo "$HOME/.local/bin/mise")
# installTools <what they are> <tool>...: from /, so that no project's versions apply. mise
# install installs the ones that are missing, and mise upgrade moves the rest to the newest
# release. A failed download is a warning, so the rest of ./install.sh still runs.
installTools() {
  local what=$1
  shift
  [[ -x "$misePath" ]] || return 0
  if ! (cd / && "$misePath" install "$@" && "$misePath" upgrade "$@") < /dev/null; then
    echo "warning: mise couldn't install $what; to try again, run: ./install.sh" >&2
  fi
}

# The search tools in mise/search-tools.toml, everywhere
linkConfig search-tools.toml dotfiles-search-tools.toml
installTools "the search tools, ripgrep, fd and yq" ripgrep fd yq

# Node.js's Linux builds need libatomic.so.1, which minimal Ubuntu installs, such as WSL's,
# don't have. Without it, mise downloads Node.js, the default or a project's, but it can't run.
if [[ "$(uname -s)" == Linux ]] && command -v apt-get &> /dev/null && ! dpkg -s libatomic1 &> /dev/null; then
  if ! sudo apt-get install -y libatomic1; then
    echo "warning: couldn't install libatomic1, which Node.js needs; to try again, run: ./install.sh" >&2
  fi
fi

# The default Node.js, Python and uv in mise/tools.toml. A dev container's own config chooses
# its tools, and a default here would come first on PATH and override them.
if [[ "${CODESPACES:-}" == true || "${REMOTE_CONTAINERS:-}" == true ]]; then
  echo "Skipping the default Node.js, Python and uv: in a dev container, its own config chooses them"
else
  # On Omarchy, no default Python; see mise/tools.omarchy.toml.
  # shellcheck source=lib/system-packages.sh
  source "$scriptDir/../lib/system-packages.sh"
  if isOmarchy; then
    linkConfig tools.omarchy.toml dotfiles-tools.toml
    installTools "the default Node.js and uv" node uv
  else
    linkConfig tools.toml dotfiles-tools.toml
    installTools "the default Node.js, Python and uv" node python uv
  fi
fi
