#!/usr/bin/env bash

# Updates this machine's setup: pulls this repo, reruns ./install.sh, then runs the doctor.
# Run `dotfiles update [--admin | --full]` in zsh, bash or PowerShell, or run ./update.sh.
# It pulls only on main with no uncommitted changes; otherwise it uses the repo as it is.
#   --admin  Run only ./admin.sh (macOS login shell and worktree exclusions). No pull or reinstall.
#   --full   Run the normal update, then the admin steps.
# Run as yourself. Only the individual commands that need admin access use sudo.

set -euo pipefail

# Everything runs from this function, so bash has read all of it before the pull can change
# this file.
main() {
  local repo branch before runAdmin=0
  repo=$(cd "$(dirname "$0")" && pwd -P)
  case "$#:${1:-}" in
    0:) ;;
    1:--admin) exec "$repo/admin.sh" ;;
    1:--full) runAdmin=1 ;;
    1:-h | 1:--help)
      usage
      return
      ;;
    *)
      # As update.ps1 does on Windows: one line on stderr that names each argument in single
      # quotes, with any single quote in it doubled, so '' and 'a b' read unambiguously.
      # The quote is in $q because bash 3.2, macOS's, would keep the backslashes of \' in a
      # double-quoted ${arg//\'/\'\'}. printf, unlike echo, leaves an argument's backslashes be.
      local arg got=() q="'"
      for arg in "$@"; do got+=("$q${arg//$q/$q$q}$q"); done
      printf '%s\n' "error: update.sh doesn't take ${got[*]}, so nothing was updated. To update, run it again with no options, --admin or --full." >&2
      usage
      return 2
      ;;
  esac

  if (( runAdmin && EUID == 0 )) && [[ "$(uname -s)" == Darwin ]]; then
    echo "Run dotfiles update --full as yourself, without sudo." >&2
    return 1
  fi

  branch=$(git -C "$repo" symbolic-ref -q --short HEAD || true)
  if [[ "$branch" != main ]]; then
    step "Not pulling $repo, since it's on ${branch:-a detached HEAD}"
  elif [[ -n "$(git -C "$repo" status --porcelain)" ]]; then
    step "Not pulling $repo, since it has uncommitted changes"
  else
    step "Pulling $repo"
    before=$(git -C "$repo" rev-parse HEAD)
    if ! git -C "$repo" pull --ff-only; then
      echo "error: couldn't pull $repo. Fix that, then run this again." >&2
      exit 1
    fi
    if [[ "$(git -C "$repo" rev-parse HEAD)" != "$before" ]]; then
      step "New on main"
      git -C "$repo" log --format='  %s' "$before..HEAD"
    fi
  fi

  # install.sh's warnings, to print again at the end, even if a step fails
  warnings=$(mktemp)
  trap repeatWarnings EXIT
  step "Running ./install.sh"
  DOTFILES_WARNINGS=$warnings DOTFILES_DEFER_ADMIN_CHECK=1 DOTFILES_DEFER_SIGN_IN=1 "$repo/install.sh"

  # The machine is updated even if the doctor finds a problem; its exit status says so.
  local doctorStatus=0
  step "Running the doctor"
  DOTFILES_DEFER_ADMIN_CHECK=$runAdmin "$repo/doctor.sh" || doctorStatus=$?

  if (( runAdmin )); then
    step "Running the admin steps"
    "$repo/admin.sh"
  fi

  repeatWarnings
  step "Done. Open a new terminal to use the new setup."
  return "$doctorStatus"
}

step() { printf '\n==> %s\n' "$1"; }

# Prints install.sh's warnings, once.
repeatWarnings() {
  if [[ -s "$warnings" ]]; then
    step "Warnings from ./install.sh"
    cat "$warnings"
  fi
  rm -f "$warnings"
}

# The help: the comment at the top of this file
usage() { sed -n '3,8p' "$0" | sed -E 's/^# ?//'; }

main "$@"
exit
