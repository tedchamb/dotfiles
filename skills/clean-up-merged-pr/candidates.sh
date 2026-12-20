#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

if [[ $# != 2 || $1 != refs/remotes/origin/?* || ( $2 != before && $2 != after ) ]]; then
  echo "usage: candidates.sh refs/remotes/origin/DEFAULT before|after" >&2
  exit 2
fi
default=$1
tip=$(git rev-parse --verify "$default^{commit}")
live=0
if [[ $2 == before ]]; then
  fetch=$(git rev-parse --git-path FETCH_HEAD)
  recent=
  if [[ -f $fetch ]]; then recent=$(find "$fetch" -type f -mmin -5 -print); fi
  if [[ -z $recent ]]; then live=1; fi
fi

{
  { git config --get-regexp '^branch\..*\.cleanupchecked$' || [[ $? == 1 ]]; } |
    awk '{ k=$1; sub(/^branch\./, "", k); sub(/\.cleanupchecked$/, "", k); print "mark\t" k "\t" $2 }'
  git for-each-ref --merged "$default" --format='merged%09%(refname:lstrip=2)' refs/heads
  git for-each-ref --sort=-committerdate --format='branch%09%(refname:lstrip=2)%09%(objectname)%09%(worktreepath)%09%(upstream)%09%(upstream:remotename)%09%(upstream:lstrip=3)%09%(upstream:track)' refs/heads
} | awk -F'\t' -v tip="$tip" -v name="${default#refs/remotes/origin/}" -v live="$live" '
  function safe(b) { return b ~ /^[A-Za-z0-9_.\/-]+$/ && b !~ /^-/ }
  $1 == "mark" { left["b" $2] = $3; next }
  $1 == "merged" { merged["b" $2] = 1; next }
  $1 != "branch" || NF != 8 || !safe($2) || "b" $2 == "b" name || $4 != "" || left["b" $2] == $3 { next }
  $5 == "" && merged["b" $2] && $3 != tip {
    if (nb++ < 10) print "merged\t" $2 "\t" $3
    next
  }
  $6 == "origin" && safe($7) && "b" $7 != "b" name && ($8 == "[gone]" || live) {
    if (ng++ < 10) print ($8 == "[gone]" ? "gone" : "live") "\t" $2 "\t" $3 "\t" $7
  }'
