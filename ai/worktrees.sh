#!/usr/bin/env bash

set -euo pipefail

if [[ "$(uname -s)" != Darwin ]]; then exit 0; fi

worktrees="$HOME/.ai-worktrees"
mkdir -p "$worktrees"

# A sticky exclusion needs no sudo and covers the folder's contents.
if tmutil addexclusion "$worktrees" &&
  tmutil isexcluded "$worktrees" | grep '^\[Excluded\]' > /dev/null; then
  echo "Time Machine excludes $worktrees"
else
  echo "warning: couldn't exclude $worktrees from Time Machine; add it in System Settings > General > Time Machine > Options" >&2
fi

echo "Spotlight setup (once per Mac): in System Settings > Spotlight > Search Privacy (or Spotlight Privacy), add $worktrees. Press Command+Shift+G in the folder picker to enter the path."
