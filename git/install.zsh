#!/usr/bin/env bash

# Sourced by zsh/install.sh, so this runs in bash despite the file name.

git --version

# ~/.gitconfig is a real file on each machine that includes the shared settings
# in this repo. Settings that tools write with `git config --global`, such as
# credential helpers, then stay on the machine instead of landing in the repo.
sharedGitconfig="$DOTFILESPATH/git/gitconfig.symlink"
gitconfig="$HOME/.gitconfig"

# Earlier versions symlinked ~/.gitconfig to the shared settings. Replace that
# symlink with a real file. Anything tools wrote into the shared file stays in
# effect through the include below until it is moved to ~/.gitconfig.
if [[ -L "$gitconfig" && "$(readlink "$gitconfig")" == */git/gitconfig.symlink ]]; then
  rm "$gitconfig"
  if [[ -n "$(git -C "$DOTFILESPATH" status --porcelain -- git/gitconfig.symlink 2>/dev/null)" ]]; then
    echo "warning: git/gitconfig.symlink has uncommitted changes, probably written by tools while ~/.gitconfig linked to it." >&2
    echo "warning: move them to ~/.gitconfig, then run: git -C '$DOTFILESPATH' checkout -- git/gitconfig.symlink" >&2
  fi
fi

if ! git config --file "$gitconfig" --get-all include.path 2>/dev/null | grep -qxF "$sharedGitconfig"; then
  # Include the shared settings first, so settings on this machine override them.
  # Writing through `>` keeps the file's permissions, and follows ~/.gitconfig
  # if it is a symlink to somewhere other than this repo.
  newGitconfig=$(mktemp)
  printf '[include]\n\tpath = %s\n' "$sharedGitconfig" > "$newGitconfig"
  if [[ -f "$gitconfig" ]]; then
    cat "$gitconfig" >> "$newGitconfig"
  fi
  cat "$newGitconfig" > "$gitconfig"
  rm "$newGitconfig"
fi

# Earlier versions also linked ~/.gitconfig.local, which git never read.
if [[ -L "$HOME/.gitconfig.local" && "$(readlink "$HOME/.gitconfig.local")" == */git/gitconfig.local.symlink ]]; then
  rm "$HOME/.gitconfig.local"
fi

# The shared settings point core.excludesfile at ~/.gitignore.
if [[ ! -e "$HOME/.gitignore" && ! -L "$HOME/.gitignore" ]]; then
  ln -s "$DOTFILESPATH/git/gitignore.symlink" "$HOME/.gitignore"
fi

# With core.excludesfile set, git stops reading its default global ignore file.
xdgGitignore="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
if [[ -s "$xdgGitignore" ]]; then
  echo "warning: git no longer reads $xdgGitignore; move any patterns you still need to $DOTFILESPATH/git/gitignore.symlink" >&2
fi
