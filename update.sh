#!/usr/bin/env bash

# Updates this machine's setup: pulls this repo, reruns ./install.sh, then runs the doctor.
# Run it as `dotfiles update` in zsh or PowerShell, or as ./update.sh. It pulls only on main
# with no uncommitted changes, so it can't lose work or mix it in; otherwise it sets the
# machine up from the repo as it is.

set -euo pipefail

# Everything runs from this function, so bash has read all of it before the pull can change
# this file.
main() {
  if [[ $# -gt 0 ]]; then
    sed -n '3,6p' "$0" | sed -E 's/^# ?//'
    if [[ "$1" == -h || "$1" == --help ]]; then exit 0; fi
    exit 2
  fi

  local repo branch before
  repo=$(cd "$(dirname "$0")" && pwd -P)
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

  step "Running ./install.sh"
  "$repo/install.sh"

  # The machine is updated even if the doctor finds a problem; its exit status says so.
  local doctorStatus=0
  step "Running the doctor"
  "$repo/doctor.sh" || doctorStatus=$?

  step "Done. Open a new terminal to use the new setup."
  return "$doctorStatus"
}

step() { printf '\n==> %s\n' "$1"; }

main "$@"
exit
