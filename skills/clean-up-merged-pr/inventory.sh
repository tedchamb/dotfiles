#!/usr/bin/env bash
# Inspect registrations from main without running Git in the folders they name.
set -euo pipefail
export LC_ALL=C
mode=${1:-}
[[ $mode == paths || $mode == summary ]] || { echo "expected paths or summary" >&2; exit 2; }
shift

registrations() {
  local field path branch first=1 approved
  git worktree list --porcelain -z |
    while IFS= read -r -d '' field; do
      case $field in
        'worktree '*) path=${field#worktree }; branch=- ;;
        'branch refs/heads/'*) branch=${field#branch refs/heads/} ;;
        '')
          if (( first )); then first=0; continue; fi
          for approved in "$@"; do
            if [[ $path -ef $approved ]]; then continue 2; fi
          done
          printf 'linked\t%s\t%q\n' "$branch" "$path"
          ;;
      esac
    done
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
  $1=="tip" && mark["b" $2]==$3 { marked++ }
  END {
    if (marked || linked)
      printf "Kept: %d marked %s, %d linked %s (%d detached). Ask for cleanup to inspect them.\n", marked, (marked==1 ? "branch" : "branches"), linked, (linked==1 ? "worktree" : "worktrees"), detached
  }'
