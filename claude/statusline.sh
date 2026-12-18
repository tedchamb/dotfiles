#!/usr/bin/env bash

# Claude Code's status line, which claude/install.sh sets as statusLine in
# ~/.claude/settings.json. Claude Code runs it after each message, with the session as JSON
# on stdin, and shows what it prints, such as:
#
#   Opus · dotfiles (main) · 23% context
#
# The model, the folder and its git branch, and how much of the context window is used,
# which Claude Code reports from version 2.1. It must be quick: it runs often.

input=$(cat)
if ! command -v jq > /dev/null 2>&1; then
  echo "Claude Code"
  exit 0
fi

# One jq call. Fields are joined with the unit separator, since read collapses empty
# fields between tabs.
IFS=$'\x1f' read -r model folder used < <(jq -r '[
    .model.display_name // "Claude",
    .workspace.current_dir // .cwd // "",
    (.context_window.used_percentage // null | if . == null then "" else (. | round | tostring) end)
  ] | join("\u001f")' <<< "$input" 2> /dev/null)
# jq for Windows ends its output with CRLF when Git Bash runs it.
used=${used%$'\r'}

line=${model:-Claude}
if [[ -n "$folder" ]]; then
  # Claude Code on Windows gives the folder with backslashes, such as C:\Users\me\dotfiles.
  if [[ "$folder" == [A-Za-z]:\\* ]]; then folder=${folder//\\//}; fi
  if [[ "$folder" == "$HOME" || "$folder" == "${USERPROFILE//\\//}" ]]; then name="~"; else name=${folder##*/}; fi
  branch=$(git -C "$folder" --no-optional-locks branch --show-current 2> /dev/null)
  if [[ -z "$branch" ]]; then
    # Detached HEAD, or not a repo (then nothing).
    branch=$(git -C "$folder" --no-optional-locks rev-parse --short HEAD 2> /dev/null)
  fi
  line+=" · $name${branch:+ ($branch)}"
fi
if [[ -n "$used" ]]; then
  line+=" · $used% context"
fi
printf '%s\n' "$line"
