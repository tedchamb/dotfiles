# shellcheck shell=bash
# Shared bash settings, for machines that keep bash as the login shell: Omarchy, whose own bash
# setup already gives the prompt, mise, fzf, zoxide and its aliases. This adds what zsh gets
# from zsh/zshrc.symlink that Omarchy doesn't have. bash/install.sh adds a line to ~/.bashrc,
# after Omarchy's own setup, that sources this file; ~/.bashrc stays a regular file.

# Interactive shells only, like the rest of ~/.bashrc.
[[ $- == *i* ]] || return 0

# This repo, from where ~/.bashrc sources this file. It doesn't source ~/.profile, as zsh does:
# on Debian and Ubuntu, ~/.profile sources ~/.bashrc, which would loop.
if [[ -z "${DOTFILESPATH:-}" ]]; then
  DOTFILESPATH=${BASH_SOURCE[0]%/bash/dotfiles.bash}
  export DOTFILESPATH
fi
if [[ -r "$DOTFILESPATH/env/env.sh" ]]; then
  # shellcheck source=env/env.sh
  . "$DOTFILESPATH/env/env.sh"
fi

# dotfiles: go to this repo. dotfiles doctor: check this machine's setup (doctor.sh).
# dotfiles update: pull this repo, rerun ./install.sh, and run the doctor (update.sh).
dotfiles() {
  if (( $# == 0 )); then
    cd "$DOTFILESPATH" || return
  elif [[ "$1" == doctor || "$1" == update ]]; then
    "$DOTFILESPATH/$1.sh" "${@:2}"
  else
    echo "usage: dotfiles [doctor | update [--admin | --full]]" >&2
    return 2
  fi
}

alias ev='env | sort'

# Add Go's bin directory to PATH.
if command -v go &> /dev/null; then
  _dotfiles_go_bin="$(go env GOPATH)/bin"
  if [[ ":$PATH:" != *":$_dotfiles_go_bin:"* ]]; then
    export PATH="$PATH:$_dotfiles_go_bin"
  fi
  unset _dotfiles_go_bin
fi

# wt NAME: start a change in its own git worktree, and go there. wt: pick a worktree to go to.
# wt done: clean up once the change's pull request is merged. See git/wt.
wt() {
  local dir
  dir=$("$DOTFILESPATH/git/wt" "$@") || return
  if [[ -d "$dir" ]]; then
    cd "$dir" || return
  elif [[ -n "$dir" ]]; then
    printf '%s\n' "$dir"
  fi
}
# Tab completes the branches that have worktrees.
_dotfiles_wt_complete() {
  local cur=${COMP_WORDS[COMP_CWORD]} branches
  branches=$(git worktree list --porcelain 2> /dev/null | sed -n 's|^branch refs/heads/||p')
  if [[ "${COMP_WORDS[0]}" == wt ]] && (( COMP_CWORD == 1 )); then branches+=$'\ndone'; fi
  mapfile -t COMPREPLY < <(compgen -W "$branches" -- "$cur")
}
complete -F _dotfiles_wt_complete wt

# Omarchy's ga and gd make worktrees too, beside the repo as ../REPO--BRANCH. These replace
# them with wt, so there's one kind of worktree: ga NAME starts a change as wt NAME does, and
# trusts its mise config as Omarchy's ga did; gd cleans up the change you're in as wt done
# does, once its pull request is merged. To get Omarchy's back, remove these two.
ga() {
  if (( $# != 1 )); then
    echo "usage: ga NAME (the same as: wt NAME)" >&2
    return 2
  fi
  wt "$1" || return
  if command -v mise &> /dev/null; then
    mise trust --quiet "$PWD" &> /dev/null || true
  fi
}
gd() {
  wt "done" "$@"
}
complete -F _dotfiles_wt_complete ga

# Ctrl+X Ctrl+A: replace what you typed, such as "find files over 100 MB changed this week",
# with a command that does it, written by Claude Code (ai/ai-command). Check it, then press
# Enter to run it; this doesn't run it.
_dotfiles_ai_command() {
  if [[ -z "${READLINE_LINE//[[:space:]]/}" ]]; then
    echo "Type what you want to do, then press Ctrl+X Ctrl+A" >&2
    return
  fi
  local result
  printf 'Asking Claude Code...\r' >&2
  if result=$("$DOTFILESPATH/ai/ai-command" --shell bash "$READLINE_LINE" 2>&1) && [[ -n "$result" ]]; then
    printf '\e[K' >&2
    READLINE_LINE=$result
    READLINE_POINT=${#READLINE_LINE}
  else
    printf '\e[K%s\n' "$result" >&2
  fi
}
if [[ -t 0 ]]; then
  bind -x '"\C-x\C-a": _dotfiles_ai_command'
fi

# Once a day, a new shell checks in the background whether this repo's main has new commits
# on GitHub. If it has, each new shell says so until you run `dotfiles update`. The check uses
# HTTPS, which needs no sign-in for a public repo, so it never asks for your SSH key.

# _dotfiles_read_ref <.git folder> <ref>: sets REPLY to the commit a ref points to. It reads
# the files git keeps refs in, since starting git would slow every new shell.
_dotfiles_read_ref() {
  REPLY=''
  if [[ -f "$1/$2" ]]; then
    REPLY=$(< "$1/$2")
  elif [[ -f "$1/packed-refs" ]]; then
    local line
    while IFS= read -r line; do
      if [[ "$line" == *" $2" ]]; then
        REPLY=${line%% *}
        break
      fi
    done < "$1/packed-refs"
  fi
}
_dotfiles_update_check() {
  local repo=$DOTFILESPATH
  # Only in a terminal, and for a clone on main: shells that scripts and the doctor start, and
  # a branch you're working on, stay quiet.
  if [[ -z "$repo" || ! -t 0 || ! -t 1 || ! -f "$repo/.git/HEAD" ]] ||
    [[ "$(< "$repo/.git/HEAD")" != 'ref: refs/heads/main' ]]; then
    return
  fi
  # Count the new commits only when main and origin/main differ.
  local REPLY mainCommit behind=0
  _dotfiles_read_ref "$repo/.git" refs/heads/main
  mainCommit=$REPLY
  _dotfiles_read_ref "$repo/.git" refs/remotes/origin/main
  if [[ -z "$mainCommit" || "$REPLY" != "$mainCommit" ]]; then
    behind=$(git -C "$repo" rev-list --count HEAD..origin/main 2> /dev/null || echo 0)
  fi
  if (( behind == 1 )); then
    printf '\e[33mdotfiles:\e[0m 1 new commit on GitHub. To get it, run: dotfiles update\n'
  elif (( behind > 1 )); then
    printf '\e[33mdotfiles:\e[0m %s new commits on GitHub. To get them, run: dotfiles update\n' "$behind"
  fi
  local stamp="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/update-check"
  if [[ -n "$(find "$stamp" -mmin -1440 2> /dev/null)" ]] || ! mkdir -p "${stamp%/*}" 2> /dev/null; then
    return
  fi
  : >| "$stamp"
  # In a subshell of its own, so bash doesn't report it as a job.
  ( (
    url=$(git -C "$repo" remote get-url origin) || exit
    case "$url" in
      git@github.com:*) url="https://github.com/${url#git@github.com:}" ;;
      ssh://git@github.com/*) url="https://github.com/${url#ssh://git@github.com/}" ;;
      https://*) ;;
      *) exit ;;
    esac
    GIT_TERMINAL_PROMPT=0 git -C "$repo" fetch --quiet --no-tags "$url" '+refs/heads/main:refs/remotes/origin/main'
  ) < /dev/null &> /dev/null & )
}
_dotfiles_update_check
unset -f _dotfiles_update_check _dotfiles_read_ref
