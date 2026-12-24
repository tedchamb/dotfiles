#!/usr/bin/env bash

# Sets up a new machine with one command, on macOS, Linux or WSL:
#
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/tedchamb/dotfiles/main/bootstrap.sh)"
#
# On a Mac, it installs Homebrew, with Apple's command-line tools, if it's missing. Then it
# clones this repo to ~/.dotfiles, or updates the clone there, runs ./install.sh, signs you
# in to gh and Claude Code if you aren't, and runs the doctor. You can run it again.
#
# DOTFILES_DIR sets where the clone goes, and DOTFILES_REPO what it clones.

set -euo pipefail

dotfilesDir="${DOTFILES_DIR:-$HOME/.dotfiles}"
dotfilesRepo="${DOTFILES_REPO:-https://github.com/tedchamb/dotfiles.git}"

step() { printf '\n==> %s\n' "$1"; }
fail() {
  echo "error: $1" >&2
  exit 1
}

# Signing in needs you at the terminal. Without one, such as in CI, it says how to sign in
# later. Run through `curl ... | bash`, the terminal isn't the script's input either, so use
# the /bin/bash -c form above.
interactive=false
if [[ -t 0 && -t 1 ]]; then
  interactive=true
fi

case "$(uname -s)" in
  Darwin)
    findBrew() {
      brewCommand=$(command -v brew || true)
      for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [[ -z "$brewCommand" && -x "$candidate" ]]; then brewCommand=$candidate; fi
      done
    }
    findBrew
    if [[ -z "$brewCommand" ]]; then
      step "Installing Homebrew, and Apple's command-line tools with it, which include git"
      brewInstaller=$(curl -fsSL --retry 5 https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
      if [[ "$interactive" == false ]]; then
        export NONINTERACTIVE=1
      fi
      /bin/bash -c "$brewInstaller"
      findBrew
      if [[ -z "$brewCommand" ]]; then
        fail "Homebrew didn't install. See https://brew.sh, then run this again"
      fi
    fi
    # For the rest of this script. brew/install.sh adds it to ~/.zprofile for new terminals.
    eval "$("$brewCommand" shellenv bash)"
    ;;
  Linux)
    if ! command -v git > /dev/null; then
      step "Installing git"
      if command -v apt-get > /dev/null; then
        sudo apt-get update
        export DOTFILES_APT_UPDATED=1
        sudo apt-get install -y git
      elif command -v pacman > /dev/null; then
        sudo pacman -S --needed --noconfirm git
      else
        fail "install git, then run this again"
      fi
    fi
    ;;
  *)
    fail "this sets up macOS and Linux, including WSL, not $(uname -s)"
    ;;
esac

if [[ -d "$dotfilesDir/.git" ]]; then
  # Update the clone only where that can't lose or mix in work: on main, with no changes.
  branch=$(git -C "$dotfilesDir" symbolic-ref -q --short HEAD || true)
  if [[ "$branch" != main ]]; then
    step "Using $dotfilesDir as it is, on ${branch:-a detached HEAD}"
  elif [[ -n "$(git -C "$dotfilesDir" status --porcelain)" ]]; then
    step "Using $dotfilesDir as it is, since it has uncommitted changes"
  else
    step "Updating $dotfilesDir"
    git -C "$dotfilesDir" pull --ff-only ||
      echo "warning: couldn't update $dotfilesDir, so this sets up the machine from it as it is" >&2
  fi
elif [[ -e "$dotfilesDir" ]]; then
  fail "$dotfilesDir is already there, and isn't a git clone. Move it, or set DOTFILES_DIR to another folder, then run this again"
else
  step "Cloning $dotfilesRepo to $dotfilesDir"
  git clone "$dotfilesRepo" "$dotfilesDir"
fi

# install.sh's warnings, to print again, once, at the end, even if a step fails
warnings=$(mktemp)
repeatWarnings() {
  if [[ -s "$warnings" ]]; then
    step "Warnings from ./install.sh"
    cat "$warnings"
  fi
  rm -f "$warnings"
}
trap repeatWarnings EXIT
step "Running ./install.sh"
DOTFILES_WARNINGS=$warnings DOTFILES_DEFER_ADMIN_CHECK=1 DOTFILES_DEFER_SIGN_IN=1 "$dotfilesDir/install.sh"

# ai/install.sh installs Claude Code there.
export PATH="$HOME/.local/bin:$PATH"

step "Signing in"
signInLater=()
if ! command -v gh > /dev/null; then
  echo "gh isn't installed, so it can't sign you in to GitHub; the doctor says how to fix that"
elif gh auth status -h github.com > /dev/null 2>&1; then
  echo "gh is signed in to GitHub"
elif [[ "$interactive" == true ]]; then
  echo "Sign in to GitHub. GitHub Copilot CLI and GitHub's MCP server use this sign-in too."
  gh auth login -h github.com || signInLater+=("gh auth login")
else
  signInLater+=("gh auth login")
fi
if ! command -v claude > /dev/null; then
  echo "Claude Code isn't installed; the doctor says how to fix that"
elif claude auth status > /dev/null 2>&1 < /dev/null; then
  echo "Claude Code is signed in"
elif [[ "$interactive" == true ]]; then
  echo "Sign in to Claude Code."
  claude auth login || signInLater+=("claude auth login")
else
  signInLater+=("claude auth login")
fi
if [[ ${#signInLater[@]} -gt 0 ]]; then
  echo "To sign in later, run:"
  printf '  %s\n' "${signInLater[@]}"
fi

step "Checking the setup"
"$dotfilesDir/doctor.sh" || true

repeatWarnings
step "Done. Open a new terminal to use the new setup."
