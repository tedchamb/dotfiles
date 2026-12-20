#!/usr/bin/env bash
# Read commit IDs on stdin. Git passes the final non-object count line through.
set -euo pipefail
export LC_ALL=C
git -C "$1" -c core.quotePath=true -c log.showSignature=false diff-tree --stdin --always --root -r \
  --no-color --no-ext-diff --no-textconv --no-renames -m \
  --format='%x01%H %s' --name-only |
  awk '
    function finish() {
      if (files > 8) print "  ... " files-8 " more paths"
      if (commit && !files) print "  (no changed paths)"
      files=commit=0
    }
    /^\001/ {
      # -m works on older Git. Only keep the first parent of a merge.
      id=substr($0,2,40)
      skip=(id == previous)
      if (skip) next
      previous=id
      finish()
      commit=1
      print id
      print "  " substr($0,43,120) (length($0)>162 ? " [shortened]" : "")
      next
    }
    /^\t/ { finish(); print substr($0,2); next }
    skip { next }
    length && ++files <= 8 {
      path=substr($0,1,180)
      if ($0 ~ /^ +$/) path="\"" path "\""
      print "  - " path (length($0)>180 ? " [shortened]" : "")
    }
    END { finish() }
  ' | cat -v
