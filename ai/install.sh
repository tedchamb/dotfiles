#!/usr/bin/env bash

# Installs the AI coding agents Claude Code (claude) and GitHub Copilot CLI (copilot) with
# their official installers, which put them in ~/.local/bin without sudo and check the
# download's checksum. Both update themselves after that, so a tool that is already
# installed, from these installers, Homebrew or npm, is left alone.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
bash "$scriptDir/worktrees.sh"

# Put ~/.local/bin on PATH: to find tools these installers put there on an earlier run, and
# so Copilot's installer doesn't offer to add it to a shell startup file (zsh and
# PowerShell already have it).
export PATH="$HOME/.local/bin:$PATH"

# installAgent <name> <command> <installer URL>
# A failed download warns instead of stopping ./install.sh; `dotfiles doctor` then reports
# the missing tool.
installAgent() {
  local name=$1 command=$2 url=$3
  if command -v "$command" > /dev/null 2>&1; then
    echo "$name is already installed: $(command -v "$command")"
    return 0
  fi
  echo "Installing $name with its installer, $url"
  local installer
  installer=$(mktemp)
  if curl -fsSL --retry 5 -o "$installer" "$url" && bash "$installer" < /dev/null; then
    rm -f "$installer"
  else
    rm -f "$installer"
    echo "warning: couldn't install $name; to install it yourself, run: curl -fsSL $url | bash" >&2
  fi
}

installAgent "Claude Code" claude https://claude.ai/install.sh
installAgent "GitHub Copilot CLI" copilot https://gh.io/copilot-install

# Link the shortcuts in ai/ from ~/.local/bin: ai-command, and git-ai-commit, which git runs
# as `git ai-commit`.
for shortcut in ai-command git-ai-commit; do
  target="${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}/ai/$shortcut"
  link="$HOME/.local/bin/$shortcut"
  if [[ -e "$link" && ! -L "$link" ]]; then
    echo "warning: $link isn't a link, so it's left alone; remove it, then rerun ./install.sh" >&2
  elif [[ "$(readlink "$link" 2> /dev/null)" != "$target" ]]; then
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$target" "$link"
  fi
done

# Copilot CLI reads ~/.copilot/instructions/*.instructions.md in every project. Link the
# shared instructions there, the ones Claude Code imports (claude/install.sh). That leaves
# ~/.copilot/copilot-instructions.md for instructions for this machine only.
sharedInstructions="${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}/claude/CLAUDE.md"
copilotHome="${COPILOT_HOME:-$HOME/.copilot}"
copilotInstructions="$copilotHome/instructions/dotfiles.instructions.md"
# Copilot CLI won't store anything, such as MCP servers, in a folder that other users can
# write to. A umask of 002, Ubuntu's default, gives new folders group write, so create its
# folder without it, and take it away from one an earlier run made.
(umask 022 && mkdir -p "$copilotHome/instructions")
chmod go-w "$copilotHome" "$copilotHome/instructions" ||
  echo "warning: couldn't keep $copilotHome private to you, so Copilot CLI may not store its settings there" >&2
if [[ -e "$copilotInstructions" && ! -L "$copilotInstructions" ]]; then
  echo "warning: $copilotInstructions is a file, so Copilot CLI doesn't read the shared instructions; move it, then rerun ./install.sh" >&2
elif [[ "$(readlink "$copilotInstructions" 2> /dev/null)" != "$sharedInstructions" ]]; then
  ln -sfn "$sharedInstructions" "$copilotInstructions"
  echo "Copilot CLI now reads the shared instructions in claude/CLAUDE.md, through $copilotInstructions"
fi

# Bootstrap and update run the doctor, which checks sign-in and gives its own hints.
if [[ "${DOTFILES_DEFER_SIGN_IN:-}" == 1 ]]; then exit 0; fi

if command -v claude > /dev/null 2>&1 && claude --help 2> /dev/null | grep -qE '^ +auth( |$)' &&
  ! claude auth status > /dev/null 2>&1; then
  echo "Next, sign in to Claude Code: claude auth login"
fi
if command -v copilot > /dev/null 2>&1 && [[ -z "${COPILOT_GITHUB_TOKEN:-}${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]] &&
  ! { command -v gh > /dev/null 2>&1 && gh auth status -h github.com > /dev/null 2>&1; }; then
  echo "Next, sign in to GitHub Copilot CLI: gh auth login (Copilot CLI uses gh's sign-in), or copilot login"
fi
