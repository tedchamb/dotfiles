#!/usr/bin/env bash

if ! command -v zsh &> /dev/null
then
  if [[ "$(uname -s)" == "Linux" ]]
  then
    sudo apt install zsh -y
  fi
fi

if [[ ! "$SHELL" == */zsh ]] && [[ -n $USER ]];
then
  sudo chsh -s "$(which zsh)" "$USER"
fi

# ~/.zshrc is a regular file on each machine that sources the shared settings
# in this repo, so installers that add to it (conda, for example) don't write
# into the repo. Set it up before installing Oh My Zsh: given an existing
# ~/.zshrc, the Oh My Zsh installer keeps it instead of writing its template,
# which would load Oh My Zsh a second time.
zshrcSymlinkPath="$DOTFILESPATH/zsh/zshrc.symlink"
zshrcPath="$HOME/.zshrc"

# Earlier versions symlinked ~/.zshrc to the shared settings on new machines.
if [[ -L "$zshrcPath" && "$(readlink "$zshrcPath")" == */zsh/zshrc.symlink ]]; then
  rm "$zshrcPath"
  if [[ -n "$(git -C "$DOTFILESPATH" status --porcelain -- zsh/zshrc.symlink 2>/dev/null)" ]]; then
    echo "warning: zsh/zshrc.symlink has uncommitted changes, probably written by installers while ~/.zshrc linked to it." >&2
    echo "warning: move them to ~/.zshrc, then run: git -C '$DOTFILESPATH' checkout -- zsh/zshrc.symlink" >&2
  fi
fi

loadZshrcCommand="source '$zshrcSymlinkPath'"
if ! grep -qxF "$loadZshrcCommand" "$zshrcPath" 2>/dev/null; then
  if [[ -s "$zshrcPath" && -n "$(tail -c 1 "$zshrcPath")" ]]; then
    echo >> "$zshrcPath"  # the last line has no newline
  fi
  echo "$loadZshrcCommand" >> "$zshrcPath"
fi

if [ ! -f "$HOME/.oh-my-zsh/oh-my-zsh.sh" ]; then
  REMOTE='https://github.com/ohmyzsh/ohmyzsh' sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" ""  --unattended --keep-zshrc
fi

if [[ "$(uname -s)" == "Linux" ]]
then
  # iTerm2 Shell Integration
  # https://iterm2.com/documentation-shell-integration.html
  curl -L https://iterm2.com/shell_integration/zsh -o ~/.iterm2_shell_integration.zsh
fi

# shellcheck source=./p10k/install.zsh
source ./p10k/install.zsh

# shellcheck source=./git/install.zsh
source ./git/install.zsh

# shellcheck source=./githubcodespace/setup.zsh
source ./githubcodespace/setup.zsh

azureSubIdCommand="export AzureSubscriptionId='16eb6e57-e88b-49c9-8acb-26048bee1f93'"
if ! (grep -F "$azureSubIdCommand" ~/.profile); then
  echo "$azureSubIdCommand" >> ~/.profile
fi

command="export GOPROXY=https://goproxy.githubapp.com/mod,https://proxy.golang.org/,direct"
if ! (grep -F "$command" ~/.profile); then
  echo "$command" >> ~/.profile
fi

command="export GOPRIVATE="
if ! (grep -F "$command" ~/.profile); then
  echo "$command" >> ~/.profile
fi

command="export GONOPROXY="
if ! (grep -F "$command" ~/.profile); then
  echo "$command" >> ~/.profile
fi

command="export GONOSUMDB=github.com/github/*"
if ! (grep -F "$command" ~/.profile); then
  echo "$command" >> ~/.profile
fi
