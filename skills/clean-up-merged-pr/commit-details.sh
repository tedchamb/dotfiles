#!/usr/bin/env bash
# Read commit IDs on stdin. Git passes the final non-object count line through.
set -euo pipefail
export LC_ALL=C
git -C "$1" -c core.quotePath=true -c log.showSignature=false diff-tree --stdin --always --root -r \
  --no-color --no-ext-diff --no-textconv --no-renames --diff-merges=first-parent \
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
      print "  " substr($0,43,120)
      next
    }
    /^\t/ { finish(); print substr($0,2); next }
    NF && ++files <= 8 { print "  - " substr($0,1,180) }
    END { finish() }
  ' | cat -v
