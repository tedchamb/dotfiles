#!/usr/bin/env bash

# Tests npm/install.sh in throwaway homes. The registry and token are made up.

set -euo pipefail

checkout=$(cd "$(dirname "$0")/.." && pwd -P)
tempDir=$(mktemp -d)
trap 'rm -rf "$tempDir"' EXIT
unset NPM_CONFIG_USERCONFIG

fail() { echo "error: $1" >&2; exit 1; }
# check <what it checks> <.npmrc before, or - for none> <.npmrc after>: runs the installer twice,
# since the second run mustn't change anything.
check() {
  local home="$tempDir/home" output
  rm -rf "$home"
  mkdir "$home"
  if [[ "$2" != - ]]; then printf '%b' "$2" > "$home/.npmrc"; fi
  output=$(HOME="$home" "$checkout/npm/install.sh" 2>&1; HOME="$home" "$checkout/npm/install.sh" 2>&1)
  printf '%b' "$3" | cmp - "$home/.npmrc" || fail "$1"
  if [[ "$output" == *made-up* ]]; then fail "$1: it printed what's in .npmrc"; fi
}
settings='registry=https://registry.example.test/\n//registry.example.test/:_authToken=made-up'

check 'no .npmrc' - 'min-release-age=3\n'
# shellcheck disable=SC2012 # one known name, and stat's options differ between macOS and Linux
[[ "$(ls -l "$tempDir/home/.npmrc" | cut -c 1-10)" == -rw------- ]] || fail 'others can read a new .npmrc'
check 'an empty .npmrc' '' 'min-release-age=3\n'
check 'other settings' "$settings\n" "$settings\nmin-release-age=3\n"
check 'no newline at the end' "$settings" "$settings\nmin-release-age=3\n"
check 'a commented-out setting' '# min-release-age=7\n' '# min-release-age=7\nmin-release-age=3\n'
check 'a longer cooldown' 'min-release-age = 7\n' 'min-release-age = 7\n'
check 'the cooldown turned off' 'min-release-age=0\n' 'min-release-age=0\n'
check 'a cutoff date' 'before=2026-01-01\n' 'before=2026-01-01\n'
check 'only the exclusions' 'min-release-age-exclude[]=example\n' 'min-release-age-exclude[]=example\nmin-release-age=3\n'

# A linked .npmrc stays a link.
home="$tempDir/linked"
mkdir "$home"
printf 'fund=false\n' > "$home/real"
ln -s real "$home/.npmrc"
HOME="$home" "$checkout/npm/install.sh" > /dev/null
[[ -L "$home/.npmrc" && "$(cat "$home/real")" == $'fund=false\nmin-release-age=3' ]] || fail 'a linked .npmrc'

# One it can't write is a warning, so the rest of ./install.sh still runs.
home="$tempDir/unwritable"
mkdir -p "$home/.npmrc"
output=$(HOME="$home" "$checkout/npm/install.sh" 2>&1) || fail 'it failed on a .npmrc it cannot write'
[[ "$output" == warning:* ]] || fail 'no warning about a .npmrc it cannot write'

echo "npm/install.sh passed"
