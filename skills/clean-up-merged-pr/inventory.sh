#!/usr/bin/env bash
# Inspect registrations from main without running Git in the folders they name.
set -euo pipefail
export LC_ALL=C
mode=${1:-}
[[ $mode == paths || $mode == summary ]] || { echo "expected paths or summary" >&2; exit 2; }
shift
legacy=0
if [[ $(git worktree list -h 2>&1) != *-z* ]]; then legacy=1; fi

ambiguous() {
  echo "Ambiguous worktree listing; check registration paths and permissions. For unusual paths use Git 2.36 or later." >&2
  exit 2
}

# Count registrations independently. Legacy porcelain also needs the actual
# paths because it has no escaping for embedded newlines.
registered() {
  local common admin link
  common=$(git rev-parse --git-common-dir) || ambiguous
  [[ ! -L $common/worktrees ]] || ambiguous
  if [[ ! -e $common/worktrees ]]; then return; fi
  [[ -r $common/worktrees && -x $common/worktrees ]] ||
    { echo "Cannot read Git's worktree registrations; check directory permissions" >&2; exit 2; }
  shopt -s nullglob dotglob
  for admin in "$common"/worktrees/*; do
    [[ ! -L $admin ]] || ambiguous
    [[ -d $admin ]] || continue
    if (( !legacy )); then printf 'admin\n'; continue; fi
    [[ -f $admin/gitdir && ! -L $admin/gitdir ]] || ambiguous
    link=''
    if IFS= read -r -d '' -n 32768 link < "$admin/gitdir"; then ambiguous; fi
    link=${link%$'\n'}
    link=${link%$'\r'}
    [[ $link == */.git && $link != *$'\n'* && $link != *$'\r'* ]] || ambiguous
    printf 'expected\t%q\n' "${link%/.git}"
  done
}

records() {
  local field path branch main next=path first=1 delimiter=''
  local args=(--porcelain)
  main=$(git rev-parse --show-toplevel) || ambiguous
  if (( legacy )); then delimiter=$'\n'; else args+=(-z); fi
  git worktree list "${args[@]}" | {
    while IFS= read -r -d "$delimiter" field; do
      case $next:$field in
        'path:worktree /'*|'path:worktree '[A-Za-z]:/*)
          path=${field#worktree }; branch=-; next='head' ;;
        'head:HEAD '*)
          [[ ${field#HEAD } =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || ambiguous
          next=branch ;;
        'branch:branch refs/heads/'?*) branch=${field#branch refs/heads/}; next=end ;;
        head:bare|branch:detached) next=end ;;
        end:locked*|end:prunable*) ;;
        end:)
          if (( first )); then
            [[ $path -ef $main ]] || ambiguous
            first=0
          else
            printf 'linked\t%s\t%q\n' "$branch" "$path"
          fi
          next=path ;;
        *) ambiguous ;;
      esac
    done
    [[ $next == path && $first == 0 && -z $field ]] || { echo "Incomplete worktree listing" >&2; exit 2; }
  }
}

registrations() {
  local approved
  {
    registered
    for approved in "$@"; do printf 'checked\t%q\n' "$approved"; done
    records
  } | awk -F'\t' -v legacy="$legacy" '
    $1=="admin" { total++; next }
    $1=="expected" { expected[$2]++; next }
    $1=="checked" { checked[$2]=1; next }
    seen[$3]++ || (legacy && expected[$3]!=1) { invalid=1; next }
    { delete expected[$3]; listed++ }
    !($3 in checked)
    END {
      for (p in expected) invalid=1
      if (invalid || (!legacy && total+0 != listed+0)) exit 2
    }' || ambiguous
}

if [[ $mode == paths ]]; then
  registrations "$@"
  exit
fi

summary=$({
  registrations "$@"
  { git config --get-regexp '^branch\..*\.cleanupchecked$' || [[ $? == 1 ]]; } |
    awk '{sub(/^branch\./, "", $1); sub(/\.cleanupchecked$/, "", $1); print "mark\t" $1 "\t" $2}' || exit 2
  git for-each-ref --format='tip%09%(refname:lstrip=2)%09%(objectname)' refs/heads
} | awk -F'\t' '
  $1=="linked" { linked++; if ($2=="-") detached++; next }
  $1=="mark" { mark["b" $2]=$3; next }
  $1=="tip" && ("b" $2 in mark) && mark["b" $2]==$3 { marked++ }
  END {
    if (marked || linked)
      printf "Kept: %d marked %s, %d worktree %s (%d detached). Ask for a read-only inventory before cleanup.\n", marked, (marked==1 ? "branch" : "branches"), linked, (linked==1 ? "registration" : "registrations"), detached
  }') || { echo "Cleanup counts unknown: inventory failed" >&2; exit 2; }
if [[ -n $summary ]]; then printf '%s\n' "$summary"; fi
