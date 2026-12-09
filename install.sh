#!/usr/bin/env bash

set -xe

cd "$(dirname "$0")" || exit
DOTFILESPATH=$(pwd -P)
export DOTFILESPATH

profilePath=~/.profile

# create .profile if it doesn't exist
if [[ ! -e "$profilePath" ]]; then
  echo '#!/usr/bin/env sh' > "$profilePath"
fi

# add DOTFILESPATH to .profile
dotFilesPathCommand="export DOTFILESPATH=$DOTFILESPATH"
if ! grep -qxF "$dotFilesPathCommand" "$profilePath"
then
  echo "$dotFilesPathCommand" >> "$profilePath"
fi

# shellcheck source=./env/install.sh
source "$DOTFILESPATH/env/install.sh"

if [[ "$(uname -s)" == "Linux" ]]
then
  sudo apt-get update

  if ! command -v curl &> /dev/null
  then
    sudo apt-get install -y curl
  fi

  # claude/install.sh merges Claude Code's shared settings with jq; macOS 15 and later have it.
  if ! command -v jq &> /dev/null
  then
    sudo apt-get install -y jq
  fi
fi

# On macOS, the Homebrew packages in brew/Brewfile
"$DOTFILESPATH/brew/install.sh"

# shellcheck source=./fonts/install.sh
source "$DOTFILESPATH/fonts/install.sh"

# shellcheck source=./zsh/install.sh
source "$DOTFILESPATH/zsh/install.sh"

if command -v pwsh &> /dev/null
then
  # shellcheck source=./pwsh/install.sh
  source "$DOTFILESPATH/pwsh/install.sh"
else
  echo "PowerShell (pwsh) not found; skipping PowerShell profile installation"
fi

"$DOTFILESPATH/logfmtpp/install.sh"

"$DOTFILESPATH/delta/install.sh"

"$DOTFILESPATH/fzf/install.sh"

"$DOTFILESPATH/zoxide/install.sh"

"$DOTFILESPATH/mise/install.sh"

"$DOTFILESPATH/ghostty/install.sh"

# Before ai/install.sh and mcp/install.sh: Copilot CLI and GitHub's MCP server use gh's sign-in.
"$DOTFILESPATH/gh/install.sh"

"$DOTFILESPATH/ai/install.sh"

"$DOTFILESPATH/vscode/install.sh"

"$DOTFILESPATH/claude/install.sh"

"$DOTFILESPATH/mcp/install.sh"

"$DOTFILESPATH/skills/install.sh"
