#!/usr/bin/env bash

# Claude Code reads ~/.claude/CLAUDE.md in every project. It stays a real file on each
# machine that imports the shared instructions in claude/CLAUDE.md, so instructions for
# one machine, and anything Claude Code writes there, stay out of this public repo.
# (Claude Code also won't edit a CLAUDE.md that is a symlink.)

set -e

DOTFILESPATH=${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}
userInstructions="$HOME/.claude/CLAUDE.md"
importLine="@$DOTFILESPATH/claude/CLAUDE.md"

if grep -qxF "$importLine" "$userInstructions" 2>/dev/null; then
  exit 0
fi

# Import the shared instructions first, then keep what the file had. Claude Code strips
# HTML comments before reading the file, so the comment costs no context. Writing
# through `>` keeps the file's permissions.
mkdir -p "$(dirname "$userInstructions")"
newInstructions=$(mktemp)
{
  echo "<!-- Shared instructions from the dotfiles repo. Add instructions for this machine below. -->"
  echo "$importLine"
  if [[ -s "$userInstructions" ]]; then
    echo
    cat "$userInstructions"
  fi
} > "$newInstructions"
cat "$newInstructions" > "$userInstructions"
rm "$newInstructions"
echo "Claude Code now reads the shared instructions in claude/CLAUDE.md, through $userInstructions"
