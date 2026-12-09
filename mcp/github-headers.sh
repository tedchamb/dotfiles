#!/usr/bin/env bash

# Prints the headers Claude Code sends to GitHub's MCP server (mcp/servers.json), which
# Claude Code runs each time it connects:
#
# - Authorization: gh's token, so the server needs no token of its own, and none is stored
#   in Claude Code's settings. gh uses $GH_TOKEN or $GITHUB_TOKEN when one is set.
# - X-MCP-Toolsets: the server's default tools, plus Actions: workflow runs and their logs.
#
# The server's URL ends in /readonly, so none of its tools can change anything.

set -euo pipefail

# Claude Code may run this with a short PATH, such as from the desktop app.
PATH="$PATH:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/home/linuxbrew/.linuxbrew/bin"

token=
if command -v gh > /dev/null 2>&1; then
  token=$(gh auth token --hostname github.com 2> /dev/null || true)
fi
token=${token:-${GH_TOKEN:-${GITHUB_TOKEN:-}}}
if [[ -z "$token" ]]; then
  echo "GitHub's MCP server uses gh's sign-in, and gh isn't signed in; run: gh auth login" >&2
  exit 1
fi
if [[ ! "$token" =~ ^[A-Za-z0-9_.-]+$ ]]; then
  echo "gh's token for github.com has unexpected characters, so it isn't sent" >&2
  exit 1
fi
printf '{"Authorization":"Bearer %s","X-MCP-Toolsets":"default,actions"}\n' "$token"
