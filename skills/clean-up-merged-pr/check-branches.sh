#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

fail() { printf 'Branch check failed: %s\n' "$1" >&2; exit 2; }
[[ $# -ge 3 ]] || fail "expected branch, PR head, default ref and optional local branches"
name=$1 head=$2 default=$3
shift 3
[[ $head =~ ^[0-9a-f]{40}$ && $default == refs/remotes/origin/* ]] || fail "invalid head or default"
git cat-file -e "$head^{commit}" || fail "missing PR head"
git cat-file -e "$default^{commit}" || fail "missing default ref"

if [[ $name != "${default#refs/remotes/origin/}" ]]; then
  # Prefix the names so awk doesn't compare numeric branch names as numbers.
  matches=$(git for-each-ref --format='%(refname:lstrip=2) %(upstream)' refs/heads |
    awk -v n="$name" '"b" $1 == "b" n || $2 == "refs/remotes/origin/" n { print $1 }') ||
    fail "can't list local branches"
  while IFS= read -r branch; do
    if [[ -n $branch ]]; then set -- "$@" "$branch"; fi
  done <<< "$matches"
fi

status=0
seen=' '
for branch in "$@"; do
  [[ $branch =~ ^[a-zA-Z0-9_./-]+$ && $branch != -* ]] || fail "unchecked branch: $(printf '%q' "$branch")"
  [[ $seen != *" $branch "* ]] || continue
  seen+="$branch "
  ref=refs/heads/$branch
  if git merge-base --is-ancestor "$ref" "$head"; then continue
  elif [[ $? != 1 ]]; then fail "can't check $branch"; fi
  commits=$(git log --no-show-signature --max-count=1001 --format='%h %s' "$ref" "^$head" "^$default" |
    awk 'NR<=10 { print substr($0,1,100) } END { if (NR) print (NR>1000 ? "1000+" : NR) " found only here" }' |
    cat -v) || fail "can't list commits on $branch"
  if [[ $commits ]]; then
    printf 'Branch %s:\n%s\n' "$branch" "$commits"
    status=1
  fi
done
exit "$status"
