#!/usr/bin/env bash
# Read commit IDs on stdin. Git passes the final non-object count line through.
set -euo pipefail
export LC_ALL=C

# Supply exactly one parent to diff-tree. With -m an empty first-parent diff
# can be omitted, and older Git doesn't have --diff-merges=first-parent.
parents() {
  local repo=$1 line summary=''
  local batch=()
  while IFS= read -r line; do
    if [[ $line == $'\t'* ]]; then summary=$line; continue; fi
    [[ $line =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid commit in findings" >&2; exit 2; }
    batch+=("$line")
    if (( ${#batch[@]} == 128 )); then
      git -C "$repo" rev-list --parents --no-walk=unsorted "${batch[@]}"
      batch=()
    fi
  done
  if (( ${#batch[@]} )); then git -C "$repo" rev-list --parents --no-walk=unsorted "${batch[@]}"; fi
  if [[ -n $summary ]]; then printf '%s\n' "$summary"; fi
}

parents "$1" | awk '/^\t/ {print; next} {print $1 (NF>1 ? " " $2 : "")}' |
git -C "$1" -c core.quotePath=true -c log.showSignature=false diff-tree --stdin --always --root -r \
  --no-color --no-ext-diff --no-textconv --no-renames --ignore-submodules=none \
  --format='%x01%H %s' --name-only |
  awk '
    function finish() {
      if (files > 8) print "  ... " files-8 " more paths"
      if (commit && !files) print "  (no changed paths)"
      files=commit=0
    }
    /^\001/ {
      finish()
      commit=1
      print substr($0,2,40)
      print "  " substr($0,43,120) (length($0)>162 ? " [shortened]" : "")
      next
    }
    /^\t/ { finish(); print substr($0,2); next }
    length && ++files <= 8 {
      path=substr($0,1,180)
      if ($0 ~ /^ | $/) path="\"" path "\""
      print "  - " path (length($0)>180 ? " [shortened]" : "")
    }
    END { finish() }
  ' | cat -v
