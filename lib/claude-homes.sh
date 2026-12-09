#!/usr/bin/env bash

# Sourced by mcp/install.sh and doctor.sh. Claude Code keeps its settings in a config home,
# ~/.claude unless CLAUDE_CONFIG_DIR names another. On Omarchy, each Claude account added
# with `omarchy agent account add` has a home of its own. Omarchy links that home's
# settings.json, CLAUDE.md and skills back to ~/.claude, so those stay one set. But it
# copies the MCP servers into the account's own .claude.json only when the account is
# added, so servers added later need adding there too.

# claudeHomes: prints each Claude Code config home on this machine, one per line, ~/.claude
# first. Asks Omarchy only when it keeps a registry of Claude accounts.
claudeHomes() {
  local registry="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/accounts/claude.json"
  printf '%s\n' "$HOME/.claude"
  if [[ -f "$registry" ]] && command -v omarchy-agent-account-state > /dev/null 2>&1; then
    omarchy-agent-account-state homes claude 2> /dev/null | cut -f 2 | grep -vxF "$HOME/.claude" | sort -u || true
  fi
}

# claudeAccountFile <home>: the file where Claude Code keeps that home's account and MCP
# servers. For ~/.claude, it's ~/.claude.json, beside it rather than in it.
claudeAccountFile() {
  if [[ "$1" == "$HOME/.claude" ]]; then
    printf '%s\n' "$HOME/.claude.json"
  else
    printf '%s\n' "$1/.claude.json"
  fi
}

# claudeIn <home> <arguments>: runs claude with that config home. For ~/.claude, it clears
# CLAUDE_CONFIG_DIR, since setting it to ~/.claude would make Claude Code use
# ~/.claude/.claude.json. OMARCHY_AGENT_CLAUDE_HOME tells Omarchy's claude, which picks the
# active account's home, to use this one instead.
claudeIn() {
  local home=$1
  shift
  if [[ "$home" == "$HOME/.claude" ]]; then
    env -u CLAUDE_CONFIG_DIR OMARCHY_AGENT_CLAUDE_HOME= claude "$@"
  else
    CLAUDE_CONFIG_DIR=$home OMARCHY_AGENT_CLAUDE_HOME=$home claude "$@"
  fi
}
