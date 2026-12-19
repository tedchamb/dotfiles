#!/usr/bin/env bash

# Adds the shared MCP servers in mcp/servers.json to Claude Code and GitHub Copilot CLI, for
# every project, and on Omarchy, to each Claude account's own config (lib/claude-homes.sh):
#
# - github: GitHub's MCP server, read-only. Claude Code signs in with gh's token, through
#   mcp/github-headers.sh. Copilot CLI has this server built in, so it's left out there.
# - microsoft-learn: Microsoft's documentation.
# - context7: documentation for libraries and frameworks.
#
# Each tool's own command adds them: claude mcp add-json and copilot mcp add. A server
# already there under the same name is left alone, so one set up differently on a machine,
# such as context7 with an API key, keeps its settings. `dotfiles doctor` checks them.

set -e

dotfilesPath="${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}"
# To find claude and copilot where ai/install.sh puts them.
export PATH="$HOME/.local/bin:$PATH"

if ! command -v jq > /dev/null 2>&1; then
  echo "warning: jq isn't installed, so the shared MCP servers weren't added" >&2
  exit 0
fi

# shellcheck source=lib/mcp.sh
source "$dotfilesPath/lib/mcp.sh"
# shellcheck source=lib/claude-homes.sh
source "$dotfilesPath/lib/claude-homes.sh"

# addClaudeServers <config directory, empty for the implicit default>
addClaudeServers() {
  local home=$1 claudeConfig="${1:-$HOME}/.claude.json" name wanted state report added=() where=""
  if [[ -n "$home" ]]; then where=" for the account in $home"; fi
  if ! report=$(mcpServerReport "$dotfilesPath" "$claudeConfig" claude); then
    echo "warning: $claudeConfig isn't valid JSON, so Claude Code's MCP servers weren't added$where" >&2
    return 0
  fi
  while IFS=$'\t' read -r name state _ wanted; do
    if [[ "$state" == missing ]]; then
      if claudeIn "$home" mcp add-json --scope user "$name" "$wanted" < /dev/null > /dev/null; then
        added+=("$name")
      else
        echo "warning: couldn't add the $name MCP server to Claude Code$where" >&2
      fi
    elif [[ "$state" == own ]]; then
      echo "Claude Code keeps its own $name MCP server, set in $claudeConfig"
    fi
  done <<< "$report"
  if (( ${#added[@]} )); then
    echo "Claude Code now has the shared MCP servers$where: ${added[*]}"
  fi
}

if command -v claude > /dev/null 2>&1; then
  addClaudeServers "$claudeConfigDir"
  while IFS= read -r accountHome; do
    addClaudeServers "$accountHome"
  done < <(omarchyClaudeHomes)
fi

# Copilot CLI has GitHub's server built in, so it gets the others.
if command -v copilot > /dev/null 2>&1; then
  copilotConfig="${COPILOT_HOME:-$HOME/.copilot}/mcp-config.json"
  if ! report=$(mcpServerReport "$dotfilesPath" "$copilotConfig" copilot-install); then
    echo "warning: $copilotConfig isn't valid JSON, so Copilot CLI's MCP servers weren't added" >&2
  else
    added=()
    while IFS=$'\t' read -r name state _ url; do
      if [[ "$state" == missing ]]; then
        if copilot mcp add --transport http "$name" "$url" < /dev/null > /dev/null; then
          added+=("$name")
        else
          echo "warning: couldn't add the $name MCP server to Copilot CLI" >&2
        fi
      elif [[ "$state" == own ]]; then
        echo "Copilot CLI keeps its own $name MCP server, set in $copilotConfig"
      fi
    done <<< "$report"
    if (( ${#added[@]} )); then
      echo "Copilot CLI now has the shared MCP servers: ${added[*]}"
    fi
  fi
fi
