#!/usr/bin/env bash

# Makes npm skip releases less than 3 days old, as mise/dotfiles.toml does for mise, so that a
# hijacked release is likely to be found before it's installed. npm has no folder of shared
# config, and ~/.npmrc holds this machine's registry and sign-ins, so this adds one line to that
# file rather than linking it, and never prints what's in it. A min-release-age or before that's
# already there is this machine's choice, and stays.

set -e

npmrc=${NPM_CONFIG_USERCONFIG:-$HOME/.npmrc}

if grep -qE '^[[:space:]]*(min-release-age|before)[[:space:]]*=' "$npmrc" 2> /dev/null; then
  exit 0
fi

# Readable only by you if it's new, since `npm login` saves its token there.
umask 077
if {
  # The last line may have no newline.
  if [[ -s "$npmrc" && -n "$(tail -c 1 "$npmrc")" ]]; then echo >> "$npmrc"; fi
  echo 'min-release-age=3' >> "$npmrc"
} 2> /dev/null; then
  echo "npm now skips releases less than 3 days old, with min-release-age in $npmrc. To skip that once, add --min-release-age=0 to the command"
else
  echo "warning: couldn't add min-release-age=3 to $npmrc, so npm installs releases as soon as they're out" >&2
fi
