#!/usr/bin/env bash

# Installs logfmtpp (https://github.com/tedchamb/logfmtpp), which pretty-prints logfmt lines,
# such as `Timestamp=... Level=Info Message=...`, as colored JSON.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

# The releases have no build for Intel Macs.
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) asset=logfmtpp-@VERSION@-darwin_arm64.tar.gz ;;
  # Static builds, so they run on older Linux releases too, such as in Codespaces.
  Linux/x86_64) asset=logfmtpp-@VERSION@-linux_amd64.tar.gz ;;
  Linux/aarch64) asset=logfmtpp-@VERSION@-linux_arm64.tar.gz ;;
  *) asset= ;;
esac

installGitHubRelease tedchamb/logfmtpp logfmtpp "$asset" "$scriptDir/bin"
