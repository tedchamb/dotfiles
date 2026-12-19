#!/usr/bin/env bash

# Sourced by the installers of tools that come from GitHub releases: delta, fzf, zoxide, mise,
# logfmtpp and, on Linux, gh.

# The latest-release page redirects to /releases/tag/<tag>. Unlike the GitHub API, it isn't
# subject to the unauthenticated rate limit that everything on the same IP address shares.
latestGitHubRelease() {
  local redirect
  redirect=$(curl -fsSI --retry 5 -o /dev/null -w '%{redirect_url}' "https://github.com/$1/releases/latest") || return 1
  [[ "$redirect" == */tag/?* ]] || return 1
  printf '%s\n' "${redirect##*/tag/}"
}

# installGitHubRelease <owner/repo> <tool> <asset> <bin folder>
#
# Installs <tool> from the latest release of <owner/repo> into <bin folder> and links it from
# ~/.local/bin, which needs no sudo; zsh/zshrc.symlink and the PowerShell profile add that
# folder to PATH. Rerunning installs a newer release when there is one.
#
# <asset> is the name of the release's .tar.gz for this platform, with @TAG@ for the release
# tag and @VERSION@ for the tag without a leading "v". Pass an empty <asset> when the releases
# have no build for this platform.
#
# If another <tool> is already on PATH, such as one from Homebrew, this leaves it in place. A
# link to <bin folder>'s own copy, such as the /usr/local/bin link that earlier logfmtpp
# installers made, isn't another one, so that copy still gets updated.
installGitHubRelease() {
  local repo=$1 tool=$2 assetPattern=$3 binDir=$4
  local toolPath="$binDir/$tool"
  local versionPath="$binDir/version"
  local symlinkPath="$HOME/.local/bin/$tool"
  local existingTool latestTag asset extractedTool

  existingTool=$(command -v "$tool" || true)
  if [[ -n "$existingTool" && "$existingTool" != "$symlinkPath" && ! "$existingTool" -ef "$toolPath" ]]; then
    if [[ "${DOTFILES_RELEASE_QUERY:-}" == 1 ]]; then return 0; fi
    echo "Using the $tool already on PATH: $existingTool"
    return 0
  fi

  if [[ -z "$assetPattern" ]]; then
    if [[ "${DOTFILES_RELEASE_QUERY:-}" == 1 ]]; then return 0; fi
    echo "Skipping $tool: its releases have no build for $(uname -s) $(uname -m); install it yourself, for example with Homebrew"
    return 0
  fi

  if [[ -n "${DOTFILES_RELEASE_TAGS:-}" && -s "$DOTFILES_RELEASE_TAGS/$tool" ]]; then
    latestTag=$(< "$DOTFILES_RELEASE_TAGS/$tool")
  elif ! latestTag=$(latestGitHubRelease "$repo"); then
    echo "Could not find the latest release of $repo" >&2
    return 1
  fi
  if [[ "${DOTFILES_RELEASE_QUERY:-}" == 1 ]]; then
    printf '%s\n' "$latestTag"
    return 0
  fi

  if [[ -x "$toolPath" && "$(cat "$versionPath" 2>/dev/null)" == "$latestTag" ]]; then
    echo "$tool $latestTag is already installed"
  else
    asset=${assetPattern//@TAG@/$latestTag}
    asset=${asset//@VERSION@/${latestTag#v}}
    echo "Downloading $asset"
    githubReleaseTempDir=$(mktemp -d)
    trap 'rm -rf "$githubReleaseTempDir"' EXIT
    curl -fsSL --retry 5 -o "$githubReleaseTempDir/$asset" "https://github.com/$repo/releases/download/$latestTag/$asset"
    mkdir "$githubReleaseTempDir/extracted"
    tar -xzf "$githubReleaseTempDir/$asset" -C "$githubReleaseTempDir/extracted"
    extractedTool=$(find "$githubReleaseTempDir/extracted" -type f -name "$tool" | head -n 1)
    if [[ -z "$extractedTool" ]]; then
      echo "$asset has no file named $tool" >&2
      return 1
    fi

    mkdir -p "$binDir"
    mv -f "$extractedTool" "$toolPath"
    chmod +x "$toolPath"
    echo "$latestTag" > "$versionPath"
    echo "Installed $tool $latestTag at $toolPath"
  fi

  if [[ -L "$symlinkPath" || -e "$symlinkPath" ]]; then
    echo "Path for symlink already exists: $symlinkPath"
  else
    echo "Adding symlink to $toolPath at $symlinkPath"
    mkdir -p "$(dirname "$symlinkPath")"
    ln -s "$toolPath" "$symlinkPath"
  fi
}
