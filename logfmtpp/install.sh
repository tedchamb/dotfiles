#!/usr/bin/env bash

# Installs logfmtpp (https://github.com/tedchamb/logfmtpp) into logfmtpp/bin and links it
# from /usr/local/bin. Its releases only have a Linux x86-64 build, so on other platforms
# (macOS, ARM) this builds the release's source instead, which needs Go and git.

set -e

repo=tedchamb/logfmtpp
scriptDir=$(cd "$(dirname "$0")" && pwd -P)
binDir="$scriptDir/bin"
toolPath="$binDir/logfmtpp"
versionPath="$binDir/version"

# The latest-release page redirects to /releases/tag/<tag>. Unlike the GitHub API, it isn't
# subject to the unauthenticated rate limit that everything on the same IP address shares.
latestTag=$(curl -fsSI --retry 5 -o /dev/null -w '%{redirect_url}' "https://github.com/$repo/releases/latest" | sed 's#.*/tag/##')
if [[ -z "$latestTag" ]]; then
  echo "Could not find the latest release of $repo" >&2
  exit 1
fi

if [[ -x "$toolPath" && "$(cat "$versionPath" 2>/dev/null)" == "$latestTag" ]]; then
  echo "logfmtpp $latestTag is already installed"
else
  tempDir=$(mktemp -d)
  trap 'rm -rf "$tempDir"' EXIT

  if [[ "$(uname -s)/$(uname -m)" == Linux/x86_64 ]]; then
    echo "Downloading logfmtpp $latestTag"
    if ! command -v unzip &> /dev/null; then
      sudo apt-get install -y unzip
    fi
    curl -fsSL --retry 5 -o "$tempDir/logfmtpp.zip" "https://github.com/$repo/releases/download/$latestTag/logfmtpp.zip"
    unzip -q "$tempDir/logfmtpp.zip" logfmtpp -d "$tempDir"
  elif command -v go &> /dev/null && command -v git &> /dev/null; then
    echo "Building logfmtpp $latestTag for $(uname -s) $(uname -m)"
    git -c advice.detachedHead=false clone -q --depth 1 --branch "$latestTag" "https://github.com/$repo.git" "$tempDir/src"
    (cd "$tempDir/src" && go build -o "$tempDir/logfmtpp" ./cmd/logfmtpp)
  else
    echo "Skipping logfmtpp: its releases have no build for $(uname -s) $(uname -m), and building it needs Go and git"
    exit 0
  fi

  mkdir -p "$binDir"
  mv -f "$tempDir/logfmtpp" "$toolPath"
  chmod +x "$toolPath"
  echo "$latestTag" > "$versionPath"
  echo "Installed logfmtpp $latestTag at $toolPath"
fi

symlinkPath=/usr/local/bin/logfmtpp
if [[ ! -L "$symlinkPath" && ! -e "$symlinkPath" ]]; then
  echo "Adding symlink to $toolPath at $symlinkPath"
  sudo mkdir -p "$(dirname "$symlinkPath")"
  sudo ln -s "$toolPath" "$symlinkPath"
else
  echo "Path for symlink already exists: $symlinkPath"
fi
