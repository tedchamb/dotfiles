#!/usr/bin/env bash

# Installs zoxide (https://github.com/ajeetdsouza/zoxide), which zsh/zshrc.symlink and the
# PowerShell profile set up as `z`, a cd that remembers where you've been.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) asset=zoxide-@VERSION@-aarch64-apple-darwin.tar.gz ;;
  Darwin/x86_64) asset=zoxide-@VERSION@-x86_64-apple-darwin.tar.gz ;;
  # Static builds, so they run on older Linux releases too, such as in Codespaces.
  Linux/x86_64) asset=zoxide-@VERSION@-x86_64-unknown-linux-musl.tar.gz ;;
  Linux/aarch64) asset=zoxide-@VERSION@-aarch64-unknown-linux-musl.tar.gz ;;
  *) asset= ;;
esac

installGitHubRelease ajeetdsouza/zoxide zoxide "$asset" "$scriptDir/bin"
