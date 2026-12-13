#!/usr/bin/env bash

# Run ./admin.sh as yourself on macOS to switch your login shell to zsh and
# set up the Time Machine and Spotlight entries for ~/.ai-worktrees.
# ./admin.sh --check only reports what's missing, without sudo or changes.

set -euo pipefail

case "$#:${1:-}" in
  0:) mode=--admin ;;
  1:--check) mode=--check ;;
  *)
    sed -n '3,5p' "$0" | sed -E 's/^# ?//'
    if [[ $# == 1 && ( "$1" == -h || "$1" == --help ) ]]; then exit 0; fi
    exit 2
    ;;
esac

if [[ "$(uname -s)" != Darwin ]]; then
  if [[ "$mode" == --admin ]]; then echo "No macOS admin steps on this platform."; fi
  exit 0
fi
if [[ "$mode" == --admin && "$EUID" == 0 ]]; then
  echo "Run ./admin.sh as yourself, not with sudo. Only the steps that need it ask for admin access." >&2
  exit 1
fi

repo=$(cd "$(dirname "$0")" && pwd -P)
account=$(id -un)

# $SHELL can still name the previous login shell until the next login.
loginShell() {
  dscl . -read "/Users/$account" UserShell | sed -n 's/^UserShell: //p'
}

status=0
if ! shell=$(loginShell) || [[ "$shell" != /* ]]; then
  echo "WARNING: Couldn't read your login shell. Left it unchanged." >&2
  status=1
elif [[ "$shell" == */zsh ]]; then
  echo "zsh is your login shell."
elif [[ "$mode" == --check ]]; then
  echo "WARNING: Your login shell is $shell. To switch to zsh, run ./admin.sh from the dotfiles repo." >&2
  status=1
else
  echo "Changing your login shell from $shell to /bin/zsh."
  if ! sudo /usr/bin/chsh -s /bin/zsh "$account" || ! shell=$(loginShell) || [[ "$shell" != /bin/zsh ]]; then
    echo "error: couldn't confirm the switch to /bin/zsh. Worktree exclusions weren't checked." >&2
    exit 1
  fi
  echo "Your next login will use /bin/zsh."
fi

bash "$repo/ai/worktrees.sh" "$mode"
exit "$status"
