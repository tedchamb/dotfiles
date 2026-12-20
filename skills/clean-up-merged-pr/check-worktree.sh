#!/usr/bin/env bash

# Run from the trusted main checkout, never from the worktree being checked.
set -eu

fail() {
  printf 'Worktree check failed for %s: %s\n' "${tree:-<unspecified>}" "$1" >&2
  exit 1
}

[[ $# == 1 ]] || fail "expected a linked worktree path"
tree=$1
[[ -z ${GIT_DIR:-}${GIT_WORK_TREE:-}${GIT_COMMON_DIR:-} ]] || fail "unset Git directory overrides first"
[[ ! -L $tree ]] || fail "the worktree folder is a symbolic link"
[[ -f $tree/.git && ! -L $tree/.git ]] || fail "expected a regular .git file"

common=$(git rev-parse --git-common-dir) || fail "can't find the main repository"
# Let Git parse both absolute and relative gitdir links without entering the worktree.
admin=$(git rev-parse --resolve-git-dir "$tree/.git") || fail "can't resolve the .git file"
[[ ! -L $common/worktrees && ${admin%/*} -ef $common/worktrees ]] ||
  fail "the .git file doesn't point into this repository's worktrees"

# The admin folder must point back to this worktree, not just any worktree of this repo.
checkLink() {
  local path
  [[ -f $admin/$1 && ! -L $admin/$1 ]] || fail "missing or linked $1"
  IFS= read -r -n 32768 path < "$admin/$1" || fail "can't read $1"
  [[ -n $path && ${#path} -lt 32768 ]] || fail "empty or oversized $1"
  case $path in
    /* | [A-Za-z]:/*) ;;
    *) path=$admin/$path ;;
  esac
  if [[ $1 == gitdir ]]; then
    [[ $path == */.git && ${path%/*} -ef $tree ]] || fail "the link back names a different worktree"
  fi
  [[ $path -ef $2 ]] || fail "the worktree's $1 doesn't match"
}

checkLink commondir "$common"
checkLink gitdir "$tree/.git"
