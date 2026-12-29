#!/usr/bin/env bash

# Run ./install.sh [--admin | --full] as yourself, not with sudo.
#   --admin  Run only ./admin.sh (macOS login shell and worktree exclusions).
#   --full   Run the normal install, then the admin steps.

set -e

case "$#:${1:-}" in
  0:) runAdmin=0 ;;
  1:--admin) exec "$(dirname "$0")/admin.sh" ;;
  1:--full) runAdmin=1; shift ;;
  *)
    sed -n '3,5p' "$0" | sed -E 's/^# ?//'
    if [[ $# == 1 && ( "$1" == -h || "$1" == --help ) ]]; then exit 0; fi
    exit 2
    ;;
esac

if (( runAdmin && EUID == 0 )) && [[ "$(uname -s)" == Darwin ]]; then
  echo "Run ./install.sh --full as yourself, without sudo." >&2
  exit 1
fi

# A step adds a warning that needs you to do something to this file, which is printed again at
# the end, even if a later step fails, since the rest of the output scrolls it away.
# bootstrap.sh and update.sh give their own file, and print it after the doctor.
installTemp=$(mktemp -d)
ownWarnings=''
finish() {
  { set +x; } 2> /dev/null
  if [[ -n "$ownWarnings" && -s "$ownWarnings" ]]; then
    printf '\nFrom earlier in this run:\n' >&2
    cat "$ownWarnings" >&2
  fi
  rm -rf "$installTemp"
}
trap finish EXIT
if [[ -z "${DOTFILES_WARNINGS:-}" ]]; then
  ownWarnings="$installTemp/warnings"
  export DOTFILES_WARNINGS="$ownWarnings"
fi

set -x

cd "$(dirname "$0")" || exit
DOTFILESPATH=$(pwd -P)
export DOTFILESPATH

profilePath=~/.profile

# create .profile if it doesn't exist
if [[ ! -e "$profilePath" ]]; then
  echo '#!/usr/bin/env sh' > "$profilePath"
fi

# add DOTFILESPATH to .profile
dotFilesPathCommand="export DOTFILESPATH=$DOTFILESPATH"
if ! grep -qxF "$dotFilesPathCommand" "$profilePath"
then
  echo "$dotFilesPathCommand" >> "$profilePath"
fi

# shellcheck source=./lib/system-packages.sh
source "$DOTFILESPATH/lib/system-packages.sh"

# shellcheck source=./env/install.sh
source "$DOTFILESPATH/env/install.sh"

if [[ "$(uname -s)" == "Linux" ]]
then
  if ! command -v curl &> /dev/null
  then
    installSystemPackage curl curl
  fi

  # claude/install.sh merges Claude Code's shared settings with jq; macOS 15 and later have it.
  if ! command -v jq &> /dev/null
  then
    installSystemPackage jq jq
  fi

  # git/gitconfig.symlink requires git-lfs's filter; on macOS, brew/Brewfile installs it.
  if ! command -v git-lfs &> /dev/null
  then
    installSystemPackage git-lfs git-lfs
  fi
fi

# On macOS, the Homebrew packages in brew/Brewfile
"$DOTFILESPATH/brew/install.sh"

if isOmarchy
then
  # Omarchy's shell setup is in bash, so keep bash, and add the shared settings to it. Its
  # JetBrainsMono Nerd Font already has the powerline symbols.
  # shellcheck source=./bash/install.sh
  source "$DOTFILESPATH/bash/install.sh"

  # zsh/install.sh sets up git everywhere else.
  # shellcheck source=./git/install.zsh
  source "$DOTFILESPATH/git/install.zsh"
else
  # shellcheck source=./fonts/install.sh
  source "$DOTFILESPATH/fonts/install.sh"

  # shellcheck source=./zsh/install.sh
  source "$DOTFILESPATH/zsh/install.sh"
fi

if command -v pwsh &> /dev/null
then
  # shellcheck source=./pwsh/install.sh
  source "$DOTFILESPATH/pwsh/install.sh"
else
  echo "PowerShell (pwsh) not found; skipping PowerShell profile installation"
fi

# On updates, overlap only the tag lookups for existing managed tools. Run
# downloads, package managers and configuration changes in the usual order.
checkReleaseTags() {
  local tool pid failed=0 pids=()
  for tool in "$@"; do
    if [[ -x "$DOTFILESPATH/$tool/bin/$tool" ]]; then
      DOTFILES_RELEASE_TAGS='' DOTFILES_RELEASE_QUERY=1 "$DOTFILESPATH/$tool/install.sh" > "$releaseTags/$tool" &
      pids+=("$!")
    fi
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || failed=1
  done
  return "$failed"
}

releaseTags="$installTemp/release-tags"
mkdir "$releaseTags"
checkReleaseTags logfmtpp delta fzf
checkReleaseTags zoxide mise gh

DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/logfmtpp/install.sh"

DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/delta/install.sh"

DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/fzf/install.sh"

DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/zoxide/install.sh"

DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/mise/install.sh"

"$DOTFILESPATH/npm/install.sh"

"$DOTFILESPATH/ghostty/install.sh"

# Before ai/install.sh and mcp/install.sh: Copilot CLI and GitHub's MCP server use gh's sign-in.
DOTFILES_RELEASE_TAGS=$releaseTags "$DOTFILESPATH/gh/install.sh"

"$DOTFILESPATH/ai/install.sh"

"$DOTFILESPATH/vscode/install.sh"

"$DOTFILESPATH/claude/install.sh"

"$DOTFILESPATH/mcp/install.sh"

"$DOTFILESPATH/skills/install.sh"

set +x
# bootstrap.sh and update.sh check after the rest of the doctor instead.
if (( runAdmin )); then
  "$DOTFILESPATH/admin.sh"
elif [[ "${DOTFILES_DEFER_ADMIN_CHECK:-}" != 1 && "$(uname -s)" == Darwin ]]; then
  "$DOTFILESPATH/admin.sh" --check || echo "Setup finished with a warning. Run ./admin.sh to finish the macOS steps." >&2
fi
