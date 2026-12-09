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
servers="$dotfilesPath/mcp/servers.json"
# To find claude and copilot where ai/install.sh puts them.
export PATH="$HOME/.local/bin:$PATH"

if ! command -v jq > /dev/null 2>&1; then
  echo "warning: jq isn't installed, so the shared MCP servers weren't added" >&2
  exit 0
fi

# The server as Claude Code gets it: a headersHelper path made absolute, and quoted for the
# shell that runs it if it needs quoting.
claudeServer() {
  jq -c --arg name "$1" --arg root "$dotfilesPath" '.[$name]
    | if .headersHelper then .headersHelper |= ($root + "/" + .
        | if test("^[A-Za-z0-9_./-]+$") then . else @sh end) else . end' "$servers"
}

# readServer <config file> <name>: the server's JSON in that config, or nothing.
readServer() {
  if [[ -s "$1" ]]; then
    jq -c --arg name "$2" '.mcpServers[$name] // empty' "$1" 2> /dev/null || true
  fi
}

# shellcheck source=lib/claude-homes.sh
source "$dotfilesPath/lib/claude-homes.sh"

# addClaudeServers <config home>: adds the shared servers that home doesn't have yet.
addClaudeServers() {
  local home=$1 claudeConfig name wanted existing added=() where=""
  claudeConfig=$(claudeAccountFile "$home")
  if [[ "$home" != "$HOME/.claude" ]]; then where=" for the account in $home"; fi
  if [[ -s "$claudeConfig" ]] && ! jq -e 'type == "object"' "$claudeConfig" > /dev/null 2>&1; then
    echo "warning: $claudeConfig isn't valid JSON, so Claude Code's MCP servers weren't added$where" >&2
    return 0
  fi
  for name in $(jq -r 'keys_unsorted[]' "$servers"); do
    wanted=$(claudeServer "$name")
    existing=$(readServer "$claudeConfig" "$name")
    if [[ -z "$existing" ]]; then
      if claudeIn "$home" mcp add-json --scope user "$name" "$wanted" < /dev/null > /dev/null; then
        added+=("$name")
      else
        echo "warning: couldn't add the $name MCP server to Claude Code$where" >&2
      fi
    elif [[ "$(jq -S . <<< "$existing")" != "$(jq -S . <<< "$wanted")" ]]; then
      echo "Claude Code keeps its own $name MCP server, set in $claudeConfig"
    fi
  done
  if (( ${#added[@]} )); then
    echo "Claude Code now has the shared MCP servers$where: ${added[*]}"
  fi
}

# Every Claude Code config home: ~/.claude, and on Omarchy, each added account's.
if command -v claude > /dev/null 2>&1; then
  while IFS= read -r claudeHome; do
    addClaudeServers "$claudeHome"
  done < <(claudeHomes)
fi

# Copilot CLI has GitHub's server built in, so it gets the others.
if command -v copilot > /dev/null 2>&1; then
  copilotConfig="${COPILOT_HOME:-$HOME/.copilot}/mcp-config.json"
  if [[ -s "$copilotConfig" ]] && ! jq -e 'type == "object"' "$copilotConfig" > /dev/null 2>&1; then
    echo "warning: $copilotConfig isn't valid JSON, so Copilot CLI's MCP servers weren't added" >&2
  else
    added=()
    for name in $(jq -r 'to_entries[] | select(.value.headersHelper == null) | .key' "$servers"); do
      url=$(jq -r --arg name "$name" '.[$name].url' "$servers")
      existing=$(readServer "$copilotConfig" "$name")
      if [[ -z "$existing" ]]; then
        if copilot mcp add --transport http "$name" "$url" < /dev/null > /dev/null; then
          added+=("$name")
        else
          echo "warning: couldn't add the $name MCP server to Copilot CLI" >&2
        fi
      elif [[ "$(jq -r '.url // empty' <<< "$existing")" != "$url" ]]; then
        echo "Copilot CLI keeps its own $name MCP server, set in $copilotConfig"
      fi
    done
    if (( ${#added[@]} )); then
      echo "Copilot CLI now has the shared MCP servers: ${added[*]}"
    fi
  fi
fi
