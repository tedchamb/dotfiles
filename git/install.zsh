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

# Sign commits and tags with an SSH key, so GitHub shows them as Verified once the key is
# added there as a signing key. These settings go in ~/.gitconfig, for this machine only:
# a codespace signs commits with GitHub's own GPG setup, which a shared gpg.format would
# break. To keep a machine from signing, set commit.gpgsign = false in its ~/.gitconfig.
if [[ "${CODESPACES:-}" != true ]] \
  && [[ -z "$(git config --file "$gitconfig" user.signingkey)" ]] \
  && [[ -z "$(git config --file "$gitconfig" commit.gpgsign)" ]]; then
  signingKey=
  for key in "$HOME/.ssh/id_ed25519.pub" "$HOME/.ssh/id_ecdsa.pub" "$HOME/.ssh/id_rsa.pub"; do
    if [[ -z "$signingKey" && -r "$key" ]]; then
      signingKey=$key
    fi
  done
  if [[ -z "$signingKey" ]]; then
    echo "note: no SSH key in ~/.ssh, so commits aren't signed; create one with ssh-keygen -t ed25519, then rerun ./install.sh" >&2
  else
    # Lets git check these signatures itself, as in git log --show-signature.
    allowedSigners="${XDG_CONFIG_HOME:-$HOME/.config}/git/allowed_signers"
    git config --file "$gitconfig" gpg.format ssh
    git config --file "$gitconfig" user.signingkey "$signingKey"
    git config --file "$gitconfig" gpg.ssh.allowedSignersFile "$allowedSigners"
    git config --file "$gitconfig" commit.gpgsign true
    git config --file "$gitconfig" tag.gpgsign true
    signerEmail=$(git config --global --includes user.email || true)
    allowedSigner="${signerEmail:-*} namespaces=\"git\" $(cut -d ' ' -f 1,2 "$signingKey")"
    mkdir -p "$(dirname "$allowedSigners")"
    if ! grep -qxF "$allowedSigner" "$allowedSigners" 2>/dev/null; then
      echo "$allowedSigner" >> "$allowedSigners"
    fi
    echo "Signing commits and tags with $signingKey. For GitHub to show them as Verified, add it there as a signing key:"
    echo "  gh auth refresh -h github.com -s admin:ssh_signing_key && gh ssh-key add '$signingKey' --type signing"
  fi
fi

# The push guard, git/push-guard: before each push, git runs it to stop a push to a public GitHub
# repository when the commits have values from ~/.config/dotfiles/private-values. It's set up here
# in ~/.gitconfig, since the path to this repo differs between machines. git runs hooks set in
# git config from version 2.54; older versions skip it, and the doctor says so.
git config --file "$gitconfig" hook.dotfiles-push-guard.command "$DOTFILESPATH/git/push-guard"
git config --file "$gitconfig" --replace-all hook.dotfiles-push-guard.event pre-push
privateValues="$HOME/.config/dotfiles/private-values"
if [[ ! -e "$privateValues" && ! -L "$privateValues" ]]; then
  mkdir -p "$(dirname "$privateValues")"
  (
    umask 077
    cat > "$privateValues" << 'VALUES'
# Values for this machine that must never be pushed to a public GitHub repository, one per
# line: work email addresses, cloud subscription and tenant IDs, internal hostnames, internal
# repository names. The push guard, git/push-guard in the dotfiles repo, looks for each one,
# ignoring case, in the commits being pushed: the lines they add, the names of their files,
# and their messages. Lines that start with # are comments.
VALUES
  )
fi
