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

pr='' base=origin fork=-
if [[ ${1:-} == --pr ]]; then
  [[ $# -ge 4 && $2 =~ ^[0-9]+$ && $3 =~ ^[A-Za-z0-9_.-]+$ ]] || fail "invalid PR or base remote"
  [[ $4 == - || $4 =~ ^[A-Za-z0-9.-]+/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || fail "invalid fork"
  pr=$2 base=$3 fork=$4
  shift 4
fi

# Read the configured merge ref even if a URL remote or narrow fetch refspec
# leaves %(upstream) empty. Keep URLs inside the pipeline, never in diagnostics.
config() {
  local pair
  { git config -z --get-regexp '^(branch\..*\.(remote|merge)|remote\..*\.url|url\..*\.insteadof)$' || [[ $? == 1 ]]; } |
    while IFS= read -r -d '' pair; do
      [[ $pair != *$'\t'* && ${pair#*$'\n'} != *$'\n'* ]] || fail "unexpected multiline configuration"
      printf 'config\t%s\t%s\n' "${pair%%$'\n'*}" "${pair#*$'\n'}"
    done
}

matches=$({
  while [[ $# -gt 0 && $1 != --paths ]]; do
    printf 'explicit\t%s\n' "$1"
    shift
  done
  if [[ $# -gt 0 || -n $pr ]]; then
    if [[ $# -gt 0 ]]; then shift; fi
    bash "$(dirname "$0")/inventory.sh" paths "$@" || exit 2
  fi
  config || exit 2
  git for-each-ref --sort=objectname --format='ref%09%(refname:lstrip=2)%09%(objectname)%09%(upstream)' refs/heads
} | awk -F'\t' -v pr="$pr" -v base="$base" -v fork="$fork" -v name="$name" -v def="${default#refs/remotes/origin/}" '
  function repo(url,    i, best, original) {
    if (url in cache) return cache[url]
    original=url
    # Git applies the longest matching insteadOf prefix once.
    for (i=1; i<=rules; i++)
      if (index(url, prefix[i]) == 1 && length(prefix[i]) > length(prefix[best])) best=i
    if (best) url=replacement[best] substr(url, length(prefix[best])+1)
    if (sub(/^[a-zA-Z+]+:\/\//, "", url)) sub(/:[0-9]+\//, "/", url)
    else sub(/:\/?/, "/", url)
    sub(/^[^\/]*@/, "", url)
    gsub(/\/+/, "/", url)
    sub(/\/$/, "", url); sub(/\.git$/, "", url)
    url=tolower(url)
    sub(/^ssh\.github\.com\//, "github.com/", url)
    return cache[original]=url
  }
  BEGIN { split(fork, parts, "/") }
  $1 == "explicit" { explicit["b" $2] = 1; next }
  $1 == "linked" && $2 != "-" {
    b="b" $2
    paths[b]=paths[b] (paths[b] ? "; " : "") $3
    next
  }
  $1 == "config" {
    key=$2
    if (sub(/^url\./, "", key)) {
      sub(/\.insteadof$/, "", key)
      prefix[++rules]=$3
      replacement[rules]=key
    } else if (sub(/^remote\./, "", key)) {
      sub(/\.url$/, "", key)
      if (!(key in url)) url[key]=$3
    }
    else {
      sub(/^branch\./, "", key)
      if (sub(/\.remote$/, "", key)) remote["b" key]=$3
      else {
        sub(/\.merge$/, "", key)
        if (!("b" key in merge)) merge["b" key]=$3
      }
    }
    next
  }
  $1 == "ref" {
    if (NF != 4) exit 2
    b="b" $2; r=remote[b]; src=repo(r in url ? url[r] : r)
    fromBase=(r == base || (src != "" && src == repo(url[base])))
    unknown=(r != "" && r != base && fork != "-" && index(src,tolower(parts[1]) "/") != 1)
    pull=(pr != "" && (fromBase || unknown) && merge[b] == "refs/pull/" pr "/head")
    tracks=(merge[b] == "refs/heads/" name)
    byName=(b == "b" name && b != "b" def)
    # Never narrow a non-default origin match based on URL parsing.
    resolved=($4 == "refs/remotes/" base "/" name && fork == "-")
    origin=($4 == "refs/remotes/origin/" name && ("b" name != "b" def || repo(url["origin"]) == tolower(fork)))
    if (fork != "-" && r == "." && sub(/^refs\/remotes\//, "", $4)) {
      cut=length($4)-length(name)
      if (cut>1 && substr($4,cut)=="/" name && repo(url[substr($4,1,cut-1)]) == tolower(fork)) resolved=1
    }
    verified=(resolved || (tracks && (fork == "-" ? fromBase : src == tolower(fork))))
    byOwner=(fork != "-" && b == "b" parts[2] "/" name)
    if ((b in explicit) || pull || byName || byOwner || origin || verified || (tracks && unknown) || (b=="b" name && b in paths)) {
      reason=(b in explicit) ? "checked worktree" : verified ? "head upstream" : (pull && fromBase) ? "PR ref" : "possible match, verify ownership"
      print $2 "\t" $3 "\t" reason "\t" paths[b]
      delete explicit[b]
    }
    delete paths[b]
  }
  END {
    # An unborn checkout has a registration but no ref for for-each-ref.
    for (b in paths) {
      if (b=="b" name || (fork!="-" && b=="b" parts[2] "/" name)) exit 2
      if (pr!="" && merge[b]=="refs/pull/" pr "/head") exit 2
      if (merge[b]=="refs/heads/" name ||
          (merge[b] ~ /^refs\/remotes\// && substr(merge[b],length(merge[b])-length(name))=="/" name)) exit 2
    }
    for (b in explicit) exit 2
  }') || fail "can't determine all local branches; check for a worktree on an unborn branch"

status=0
incomplete=0
previous=''
while IFS=$'\t' read -r branch tip reason paths; do
  [[ -n $branch ]] || continue
  [[ $branch =~ ^[a-zA-Z0-9_./-]+$ && $branch != -* ]] || fail "unchecked branch: $(printf '%q' "$branch")"
  if [[ -n $paths ]]; then
    printf '%s (%s): verify ownership, then rerun with these worktrees: %s\n' "$branch" "$reason" "$paths" >&2
    incomplete=1
  fi
  # Adjacent aliases at the same tip share one history walk.
  if [[ $tip != "$previous" ]]; then
    previous=$tip
    if git merge-base --is-ancestor "$tip" "$head"; then commits=''
    elif [[ $? == 1 ]]; then
      commits=$(git rev-list --max-count=1001 "$tip" "^$head" "^$default" |
        awk 'NR<=10; END {if (NR) print "\t" (NR>1000 ? "1000+" : NR) " not in PR or default"}') ||
        fail "can't list commits on $branch"
      if [[ -n $commits ]]; then
        commits=$(printf '%s\n' "$commits" | bash "$(dirname "$0")/commit-details.sh" .) ||
          fail "can't describe commits on $branch"
      fi
    else fail "can't check $branch"; fi
  fi
  if [[ $commits ]]; then
    printf 'Branch %s:\n  %s\n%s\n' "$branch" "$reason" "$commits"
    status=1
  fi
done <<< "$matches"
if (( incomplete )); then exit 2; fi
exit "$status"
