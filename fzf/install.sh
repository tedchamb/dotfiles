#!/usr/bin/env bash

# Installs fzf (https://github.com/junegunn/fzf), the fuzzy finder that zsh/zshrc.symlink
# binds to Ctrl-R, Ctrl-T and Alt-C. Package managers often have a release too old for
# `fzf --zsh`, so this installs the latest one.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) asset=fzf-@VERSION@-darwin_arm64.tar.gz ;;
  Darwin/x86_64) asset=fzf-@VERSION@-darwin_amd64.tar.gz ;;
  Linux/x86_64) asset=fzf-@VERSION@-linux_amd64.tar.gz ;;
  Linux/aarch64) asset=fzf-@VERSION@-linux_arm64.tar.gz ;;
  *) asset= ;;
esac

installGitHubRelease junegunn/fzf fzf "$asset" "$scriptDir/bin"
