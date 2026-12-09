#!/usr/bin/env bash

# Sourced by zsh/install.sh, so this runs in bash despite the file name.

p10kThemePath="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
if [[ ! -d "$p10kThemePath" ]]; then
  git clone --depth=1 https://github.com/romkatv/powerlevel10k "$p10kThemePath"
fi

if [[ ! -L "$HOME/.p10k.zsh" && ! -e "$HOME/.p10k.zsh" ]]; then
  ln -s "$DOTFILESPATH/p10k/p10k.zsh.symlink" "$HOME/.p10k.zsh"
fi
