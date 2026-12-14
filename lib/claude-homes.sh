#!/usr/bin/env bash

# shellcheck source=lib/system-packages.sh
source "${BASH_SOURCE[0]%/*}/system-packages.sh"

# Only Omarchy shares settings, instructions and skills across accounts through ~/.claude.
# Elsewhere, use the profile the caller selected. Keep an implicit default distinct from an
# explicit CLAUDE_CONFIG_DIR=~/.claude: only the former puts .claude.json directly in $HOME.
claudeConfigDir=${CLAUDE_CONFIG_DIR:-}
if isOmarchy; then claudeConfigDir=''; fi
claudeHome=${claudeConfigDir:-$HOME/.claude}

# Omarchy copies MCP servers only when it adds an account. List the extra homes to update.
omarchyClaudeHomes() {
  local registry="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/accounts/claude.json"
  if [[ -f "$registry" ]] && isOmarchy && command -v omarchy-agent-account-state > /dev/null 2>&1; then
    omarchy-agent-account-state homes claude 2> /dev/null | cut -f 2 | grep -vxF "$claudeHome" | sort -u || true
  fi
}

# Only Omarchy's launcher needs an override to select an account instead of the active one.
claudeIn() {
  local home=$1
  shift
  if ! isOmarchy; then
    claude "$@"
  elif [[ -z "$home" ]]; then
    env -u CLAUDE_CONFIG_DIR OMARCHY_AGENT_CLAUDE_HOME= claude "$@"
  else
    CLAUDE_CONFIG_DIR=$home OMARCHY_AGENT_CLAUDE_HOME=$home claude "$@"
  fi
}
