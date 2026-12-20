#!/usr/bin/env bash
# Inspect registrations from main without running Git in the folders they name.
set -euo pipefail
export LC_ALL=C
mode=${1:-}
[[ $mode == paths || $mode == summary ]] || { echo "expected paths or summary" >&2; exit 2; }
shift

records() {
  local field next=path
  if [[ $(git worktree list -h 2>&1) == *-z* ]]; then
    git worktree list --porcelain -z
  else
    # A newline in a legacy path must not end the record before HEAD.
    git worktree list --porcelain | {
      while IFS= read -r field; do
        case $next:$field in
          'path:worktree /'*|'path:worktree '[A-Za-z]:/*) next='head' ;;
          'head:HEAD '*) next=branch ;;
          head:bare|'branch:branch refs/heads/'*|branch:detached) next=end ;;
          end:locked*|end:prunable*) ;;
          end:) next=path ;;
          *) echo "Ambiguous worktree listing; use Git 2.36 or later" >&2; exit 2 ;;
        esac
        printf '%s\0' "$field"
      done
      [[ $next == path ]] || { echo "Incomplete worktree listing" >&2; exit 2; }
    }
  fi
}

registrations() {
  local field path branch first=1 approved
  {
    for approved in "$@"; do printf 'checked\t%q\n' "$approved"; done
    records |
    while IFS= read -r -d '' field; do
      case $field in
        'worktree '*) path=${field#worktree }; branch=- ;;
        'branch refs/heads/'*) branch=${field#branch refs/heads/} ;;
        '')
          if (( first )); then first=0; continue; fi
          printf 'linked\t%s\t%q\n' "$branch" "$path"
          ;;
      esac
    done
  } | awk -F'\t' '$1=="checked" { checked[$2]=1; next } !($3 in checked)'
}

if [[ $mode == paths ]]; then
  registrations "$@"
  exit
fi

{
  registrations "$@"
  { git config --local --get-regexp '^branch\..*\.cleanupchecked$' || [[ $? == 1 ]]; } |
    awk '{sub(/^branch\./, "", $1); sub(/\.cleanupchecked$/, "", $1); print "mark\t" $1 "\t" $2}'
  git for-each-ref --format='tip%09%(refname:lstrip=2)%09%(objectname)' refs/heads
} | awk -F'\t' '
  $1=="linked" { linked++; if ($2=="-") detached++; next }
  $1=="mark" { mark["b" $2]=$3; next }
  $1=="tip" && ("b" $2 in mark) && mark["b" $2]==$3 { marked++ }
  END {
    if (marked || linked)
      printf "Kept: %d marked %s, %d linked %s (%d detached). Ask for a read-only inventory before cleanup.\n", marked, (marked==1 ? "branch" : "branches"), linked, (linked==1 ? "worktree" : "worktrees"), detached
  }'
