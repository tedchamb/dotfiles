#!/usr/bin/env bash

# Run from the trusted main checkout, never from the worktree being checked.
set -eu

fail() {
  printf 'Worktree check failed for %s: %s\n' "${tree:-<unspecified>}" "$1" >&2
  exit 1
}

[[ $# == 1 ]] || fail "expected a linked worktree path"
tree=$1
[[ $tree == /* || $tree == [A-Za-z]:/* ]] || fail "expected an absolute path"
[[ $tree != */ && $tree != */. && $tree != */.. ]] || fail "use the exact path from git worktree list"
[[ -z ${GIT_DIR:-}${GIT_WORK_TREE:-}${GIT_COMMON_DIR:-} ]] ||
  fail "unset GIT_DIR, GIT_WORK_TREE and GIT_COMMON_DIR first"
[[ ! -L $tree ]] || fail "the worktree folder is a symbolic link"

# Check the files before asking Git to resolve .git, which also reads commondir.
readPath() {
  local folder=$1 file=$2 prefix=${3:-}
  [[ -f $folder/$file && ! -L $folder/$file ]] || fail "expected a regular $file file"
  path=
  # A normal read reaches EOF, not a NUL or the size limit. The final LF is optional.
  if LC_ALL=C IFS= read -r -d '' -n 32768 path < "$folder/$file"; then
    fail "oversized or invalid $file"
  fi
  path=${path%$'\n'}
  path=${path%$'\r'}
  [[ $path == "$prefix"?* && $path != *$'\n'* ]] || fail "invalid $file"
  path=${path#"$prefix"}
  case $path in
    /* | [A-Za-z]:/*) ;;
    *) path=$folder/$path ;;
  esac
}

common=$(git rev-parse --git-common-dir) || fail "can't find the main repository"
readPath "$tree" .git 'gitdir: '
admin=$path
[[ ! -L $common/worktrees && ! -L $admin && ${admin%/*} -ef $common/worktrees ]] ||
  fail "the .git file doesn't point into this repository's worktrees"
readPath "$admin" commondir
[[ $path -ef $common ]] || fail "the common directory doesn't match"
readPath "$admin" gitdir
[[ $path == */.git && ${path%/*} -ef $tree && $path -ef $tree/.git ]] ||
  fail "the link back names a different worktree"
resolved=$(git rev-parse --resolve-git-dir "$tree/.git") || fail "can't resolve the .git file"
[[ $resolved -ef $admin ]] || fail "Git resolved a different worktree"
