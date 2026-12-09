#!/usr/bin/env bash

# Installs delta (https://github.com/dandavison/delta), the pager that git/gitconfig.symlink
# uses for diffs, into delta/bin and links it from ~/.local/bin, which needs no sudo. Without
# delta, git pages through $PAGER or less as before.

set -e

repo=dandavison/delta
scriptDir=$(cd "$(dirname "$0")" && pwd -P)
binDir="$scriptDir/bin"
toolPath="$binDir/delta"
versionPath="$binDir/version"
# zsh/zshrc.symlink and the PowerShell profile add ~/.local/bin to PATH.
symlinkPath="$HOME/.local/bin/delta"

# Another delta is already on PATH, such as one from Homebrew. Don't hide it.
existingTool=$(command -v delta || true)
if [[ -n "$existingTool" && "$existingTool" != "$symlinkPath" ]]; then
  echo "Using the delta already on PATH: $existingTool"
  exit 0
fi

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) target=aarch64-apple-darwin ;;
  # The static build, so it runs on older Linux releases too, such as in Codespaces.
  Linux/x86_64) target=x86_64-unknown-linux-musl ;;
  Linux/aarch64) target=aarch64-unknown-linux-gnu ;;
  *)
    echo "Skipping delta: its releases have no build for $(uname -s) $(uname -m); install it yourself, for example with Homebrew"
    exit 0
    ;;
esac

# The latest-release page redirects to /releases/tag/<tag>. Unlike the GitHub API, it isn't
# subject to the unauthenticated rate limit that everything on the same IP address shares.
latestTag=$(curl -fsSI --retry 5 -o /dev/null -w '%{redirect_url}' "https://github.com/$repo/releases/latest" | sed 's#.*/tag/##')
if [[ -z "$latestTag" ]]; then
  echo "Could not find the latest release of $repo" >&2
  exit 1
fi

if [[ -x "$toolPath" && "$(cat "$versionPath" 2>/dev/null)" == "$latestTag" ]]; then
  echo "delta $latestTag is already installed"
else
  echo "Downloading delta $latestTag for $target"
  tempDir=$(mktemp -d)
  trap 'rm -rf "$tempDir"' EXIT
  asset="delta-$latestTag-$target.tar.gz"
  curl -fsSL --retry 5 -o "$tempDir/$asset" "https://github.com/$repo/releases/download/$latestTag/$asset"
  tar -xzf "$tempDir/$asset" -C "$tempDir"
  extractedTool="$tempDir/delta-$latestTag-$target/delta"
  if [[ ! -f "$extractedTool" ]]; then
    echo "$asset has no delta-$latestTag-$target/delta" >&2
    exit 1
  fi

  mkdir -p "$binDir"
  mv -f "$extractedTool" "$toolPath"
  chmod +x "$toolPath"
  echo "$latestTag" > "$versionPath"
  echo "Installed delta $latestTag at $toolPath"
fi

if [[ -L "$symlinkPath" || -e "$symlinkPath" ]]; then
  echo "Path for symlink already exists: $symlinkPath"
else
  echo "Adding symlink to $toolPath at $symlinkPath"
  mkdir -p "$(dirname "$symlinkPath")"
  ln -s "$toolPath" "$symlinkPath"
fi
