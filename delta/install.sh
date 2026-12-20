#!/usr/bin/env bash

# Installs delta (https://github.com/dandavison/delta), the pager that git/gitconfig.symlink
# uses for diffs. Without delta, git pages through $PAGER or less as before.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) asset=delta-@TAG@-aarch64-apple-darwin.tar.gz ;;
  # The static build, so it runs on older Linux releases too, such as in Codespaces.
  Linux/x86_64) asset=delta-@TAG@-x86_64-unknown-linux-musl.tar.gz ;;
  Linux/aarch64) asset=delta-@TAG@-aarch64-unknown-linux-gnu.tar.gz ;;
  *) asset= ;;
esac

# On Arch and Omarchy, pacman's git-delta is current, and updates with the rest of the system.
# shellcheck source=lib/system-packages.sh
source "$scriptDir/../lib/system-packages.sh"
if [[ "$(systemPackageManager)" == pacman ]] && ! command -v delta &> /dev/null; then
  if [[ "${DOTFILES_RELEASE_QUERY:-}" == 1 ]]; then exit 0; fi
  installSystemPackage "" git-delta
fi

installGitHubRelease dandavison/delta delta "$asset" "$scriptDir/bin"
