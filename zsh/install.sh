#!/usr/bin/env bash

# shellcheck source=./lib/system-packages.sh
source "$DOTFILESPATH/lib/system-packages.sh"

if ! command -v zsh &> /dev/null
then
  installSystemPackage zsh zsh
fi

# On macOS, only the explicit admin steps change the login shell.
if [[ "$(uname -s)" != Darwin && "$SHELL" != */zsh && -n "$USER" ]]
then
  if ! zshPath=$(type -P zsh) || [[ "$zshPath" != /* || ! -x "$zshPath" ]]; then
    echo "error: couldn't find zsh on PATH; your login shell wasn't changed" >&2
    exit 1
  fi
  sudo chsh -s "$zshPath" "$USER"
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

# Plugins that zsh/zshrc.symlink loads: suggestions from history as you type, and commands
# colored by whether they exist.
for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
  pluginPath="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/$plugin"
  if [[ ! -d "$pluginPath" ]]; then
    git clone -q --depth=1 "https://github.com/zsh-users/$plugin" "$pluginPath"
  fi
done

# Debian and Ubuntu's /etc/zsh/zshrc runs compinit, and Oh My Zsh runs it again. Skip the
# first, as that file allows: it slows every new shell, and if any completion folder is
# writable by other users, it stops to ask whether to load it, and a shell without a
# terminal can't answer, so it prints errors.
skipGlobalCompinit='skip_global_compinit=1'
if grep -q skip_global_compinit /etc/zsh/zshrc 2>/dev/null && ! grep -qxF "$skipGlobalCompinit" ~/.zshenv 2>/dev/null; then
  if [[ -s ~/.zshenv && -n "$(tail -c 1 ~/.zshenv)" ]]; then
    echo >> ~/.zshenv  # the last line has no newline
  fi
  echo "# Oh My Zsh runs compinit; don't also run it in /etc/zsh/zshrc (zsh/install.sh)" >> ~/.zshenv
  echo "$skipGlobalCompinit" >> ~/.zshenv
fi

if [[ "$(uname -s)" == "Linux" ]]
then
  # iTerm2 Shell Integration, for connecting from iTerm2
  # https://iterm2.com/documentation-shell-integration.html
  if [[ ! -f ~/.iterm2_shell_integration.zsh ]]; then
    curl -fsSL --retry 5 -o ~/.iterm2_shell_integration.zsh https://iterm2.com/shell_integration/zsh
  fi
fi

# shellcheck source=./p10k/install.zsh
source "$DOTFILESPATH/p10k/install.zsh"

# shellcheck source=./git/install.zsh
source "$DOTFILESPATH/git/install.zsh"
