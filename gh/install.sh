#!/usr/bin/env bash

# Installs the GitHub CLI, gh (https://github.com/cli/cli), on Linux and WSL. GitHub Copilot
# CLI and GitHub's MCP server (mcp/github-headers.sh) use gh's sign-in: gh auth login.
#
# On macOS, brew/Brewfile installs gh. A gh that's already on PATH, such as in Codespaces, is
# left alone. Rerunning ./install.sh updates the one this installs.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/github-release.sh
source "$scriptDir/../lib/github-release.sh"

case "$(uname -s)/$(uname -m)" in
  Darwin/*)
    echo "Skipping gh: on macOS, brew/Brewfile installs it"
    exit 0
    ;;
  # gh's builds are static, so they run on any Linux release.
  Linux/x86_64) asset=gh_@VERSION@_linux_amd64.tar.gz ;;
  Linux/aarch64) asset=gh_@VERSION@_linux_arm64.tar.gz ;;
  *) asset= ;;
esac

installGitHubRelease cli/cli gh "$asset" "$scriptDir/bin"
