#!/usr/bin/env bash

# Sourced by install.sh. Sets up environment variables: env/env.sh in this repo holds
# the ones for every machine, and ~/.config/dotfiles/env.local the ones for this
# machine only. ~/.profile sources env/env.sh, which sources env.local, and the
# PowerShell profile reads both files.

envPath="$DOTFILESPATH/env/env.sh"
envLocalPath="$HOME/.config/dotfiles/env.local"

loadEnvCommand="if [ -r '$envPath' ]; then . '$envPath'; fi"
# A machine set up before this run has a ~/.profile that sources an env/env.sh already.
setUpBefore=false
if grep -q '/env/env\.sh' ~/.profile 2> /dev/null; then
  setUpBefore=true
fi
if ! grep -qxF "$loadEnvCommand" ~/.profile; then
  if [[ -s ~/.profile && -n "$(tail -c 1 ~/.profile)" ]]; then
    echo >> ~/.profile  # the last line has no newline
  fi
  echo "$loadEnvCommand" >> ~/.profile
fi

# On Omarchy, uwsm sets up the desktop session's environment, and reads ~/.profile only when
# Hyprland starts from a login shell. Give the session the variables and DOTFILESPATH through
# a file in uwsm's env.d, so apps started from the launcher or a keybinding get them too, such
# as VS Code and Claude Code. They take effect from the next login.
if isOmarchy; then
  uwsmEnvPath="${XDG_CONFIG_HOME:-$HOME/.config}/uwsm/env.d/dotfiles"
  uwsmEnv="# Written by the dotfiles installer (env/install.sh); rerunning it rewrites this file.
export DOTFILESPATH='$DOTFILESPATH'
$loadEnvCommand"
  if [[ "$(cat "$uwsmEnvPath" 2> /dev/null)" != "$uwsmEnv" ]]; then
    mkdir -p "$(dirname "$uwsmEnvPath")"
    printf '%s\n' "$uwsmEnv" > "$uwsmEnvPath"
    echo "The desktop session gets the environment variables through $uwsmEnvPath, from your next login"
  fi
fi

if [[ ! -e "$envLocalPath" ]]; then
  mkdir -p "$(dirname "$envLocalPath")"
  # Readable only by you, since it holds values that aren't public.
  (umask 077 && cp "$DOTFILESPATH/env/env.local.template" "$envLocalPath")
  echo "Created $envLocalPath for this machine's environment variables. Set any this machine needs there"
fi

# The rest reads values that aren't public, which install.sh's trace would print, so it runs
# without the trace.
case $- in
  *x*) traceWasOn=true ;;
  *) traceWasOn=false ;;
esac
{ set +x; } 2> /dev/null

# Earlier versions set the Go module proxy settings on every machine: in ~/.profile, then in
# env/env.sh. They're internal, so this public repo no longer has them, and each machine keeps
# its own in env.local. These match the values those versions set, without naming them.
goProxyShape='https://[A-Za-z0-9.:_/-]+/mod,https://proxy\.golang\.org/,direct'
goNoSumDbShape='github\.com/[A-Za-z0-9_.-]+/\*'
goHeading=(
  '# Go module proxy settings, which env/env.sh used to set on every machine. Set them if this'
  "# machine uses a private Go module proxy; comment them out or delete them if it doesn't."
)
# The installer keeps those settings once per machine, then leaves them to you, while this file
# is there.
goSettingsMarker="$HOME/.config/dotfiles/go-settings-moved"
envLocalSets() { grep -qE "^[[:space:]]*export[[:space:]]+$1=" "$envLocalPath" 2> /dev/null; }
# Whether env.local names a variable anywhere, such as in an export, set or commented out, or
# an unset: that's this machine's choice.
envLocalMentions() { grep -qE "(^|[^A-Za-z0-9_])$1([^A-Za-z0-9_]|\$)" "$envLocalPath" 2> /dev/null; }
# Adds each argument to env.local as a line.
appendToEnvLocal() {
  # It holds values that aren't public, so make it readable only by you, as a new one is.
  chmod go-rwx "$envLocalPath"
  if [[ -s "$envLocalPath" && -n "$(tail -c 1 "$envLocalPath")" ]]; then
    echo >> "$envLocalPath"  # the last line has no newline
  fi
  printf '%s\n' "$@" >> "$envLocalPath"
}
# Adds Go settings to env.local, below the heading that says what they're for.
appendGoLines() {
  if grep -qxF "${goHeading[0]}" "$envLocalPath"; then
    appendToEnvLocal "$@"
  else
    appendToEnvLocal '' "${goHeading[@]}" "$@"
  fi
}
# Prints NAME=value for each Go setting that the earlier env/env.sh set, from this clone's
# history: the newest commits come first, so a name's first removed line has its last value.
# Without git, in a shallow clone, or in one whose history was rewritten, there are none. The
# variables unset would read another repo's history.
oldEnvShValues() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY GIT_TERMINAL_PROMPT=0 \
    git -C "$DOTFILESPATH" log --format= --patch --no-color --no-ext-diff --no-textconv \
    -G '^export (GOPROXY|GONOSUMDB)=' -- env/env.sh 2> /dev/null |
    LC_ALL=C awk '/^-export (GOPROXY|GONOSUMDB)=/ { line = substr($0, 9); name = substr(line, 1, index(line, "=") - 1); if (!(name in seen)) { seen[name] = 1; print line } }' ||
    true
}
# Joins its arguments as "a", "a and b", or "a, b and c".
joinWithAnd() {
  local joined=''
  while [[ $# -gt 0 ]]; do
    joined="$joined$1"
    shift
    if [[ $# -gt 1 ]]; then joined="$joined, "; elif [[ $# -eq 1 ]]; then joined="$joined and "; fi
  done
  printf '%s' "$joined"
}

# Earlier versions also appended settings to ~/.profile one by one, above the line that
# sources env/env.sh. env.local comes after them, so moving them there keeps their effect.
# Only the lines above it go: a line below it overrides env.local, so it stays. awk runs in the
# C locale, where macOS's awk doesn't stop at a byte that isn't valid UTF-8.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=$goProxyShape|GONOSUMDB=$goNoSumDbShape|GOPRIVATE=|GONOPROXY=)\$"
oldLines=$(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
  awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"]' ~/.profile)

if [[ ! -O "$envLocalPath" || ! -w "$envLocalPath" || ! -r "$envLocalPath" ]]; then
  # Such as one that a run with sudo left: it keeps what it has, and so does ~/.profile.
  if [[ -n "$oldLines" || ! -e "$goSettingsMarker" ]]; then
    echo "warning: you can't change $envLocalPath, so it doesn't have the settings that earlier versions set, such as the Go module proxy settings, and new shells may not get them. Make it yours, such as with: sudo chown \"\$USER\" '$envLocalPath', then run: dotfiles update" >&2
  fi
else
  if [[ -n "$oldLines" && ! -w ~/.profile ]]; then
    echo "warning: ~/.profile has settings that earlier versions added, but you can't change it, so they stay there. Make it yours, such as with: sudo chown \"\$USER\" ~/.profile, then run: dotfiles update" >&2
  elif [[ -n "$oldLines" ]]; then
    newProfile=$(mktemp)
    OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
      awk 'loaded || $0 !~ ENVIRON["OLD_LINES"] { print } $0 == ENVIRON["LOAD_ENV"] { loaded = 1 }' ~/.profile > "$newProfile"
    # Such a line can be all there is between an if's then and fi, which can't be empty.
    if ! sh -n "$newProfile" 2> /dev/null && sh -n ~/.profile 2> /dev/null; then
      # shellcheck disable=SC2207 # one word per line number
      lineNumbers=($(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
        awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"] { print NR }' ~/.profile))
      if [[ ${#lineNumbers[@]} -eq 1 ]]; then where="line"; else where="lines"; fi
      echo "warning: ~/.profile has settings that earlier versions added, on $where $(joinWithAnd "${lineNumbers[@]}"), but removing them would leave a block there empty, so they stay. Move them to $envLocalPath yourself, or delete them if it has those settings already" >&2
    else
      for name in AzureSubscriptionId GOPROXY GONOSUMDB; do
        oldLine=$({ grep "^export $name=" <<< "$oldLines" || true; } | tail -n 1)
        if [[ -z "$oldLine" ]]; then
          continue
        elif envLocalSets "$name"; then
          # env.local's own value wins, as it did before; keep this one too, so it isn't lost.
          line="# $oldLine"
          message="Copied $name from ~/.profile to $envLocalPath, commented out, since $envLocalPath sets it already"
        else
          line=$oldLine
          message="Moved $name from ~/.profile to $envLocalPath"
        fi
        if [[ "$name" == AzureSubscriptionId ]]; then
          appendToEnvLocal "$line"
        else
          appendGoLines "$line"
        fi
        echo "$message"
      done
      cat "$newProfile" > ~/.profile
      echo "Removed the settings earlier versions added to ~/.profile"
    fi
    rm "$newProfile"
  fi

  # Once per machine, for each Go setting that env.local doesn't name yet, keep the value earlier
  # versions set: from the shell running the installer, if it loaded the earlier env/env.sh, or
  # else, on a machine set up before, from this clone's history. A machine whose shell has a
  # value of another shape, or neither, gets the name commented out. After that, env.local is
  # this machine's to change. A codespace gets these from Codespaces secrets instead.
  if [[ ! -e "$goSettingsMarker" ]]; then
    goLines=()
    goSaved=()
    goMissing=()
    oldEnvSh=''
    for name in GOPROXY GONOSUMDB; do
      if envLocalMentions "$name"; then
        continue
      fi
      case "$name" in
        GOPROXY) shape=$goProxyShape ;;
        GONOSUMDB) shape=$goNoSumDbShape ;;
      esac
      value=''
      ownValue=false
      if [[ "${CODESPACES:-}" != true ]]; then
        value=${!name:-}
        if [[ -n "$value" && ! "$value" =~ ^${shape}$ ]]; then
          # This machine sets its own, somewhere else, so it doesn't get the earlier one.
          value=''
          ownValue=true
        elif [[ -z "$value" && "$setUpBefore" == true ]]; then
          if [[ -z "$oldEnvSh" ]]; then
            oldEnvSh="$(oldEnvShValues)"$'\n'
          fi
          value=$(sed -n "s/^$name=//p" <<< "$oldEnvSh")
          value=${value#\'}
          value=${value%\'}
          if [[ ! "$value" =~ ^${shape}$ ]]; then
            value=''
          fi
        fi
      fi
      if [[ -n "$value" ]]; then
        goLines+=("export $name='$value'")
        goSaved+=("$name")
      else
        goLines+=("# export $name=")
        if [[ "$ownValue" != true ]]; then
          goMissing+=("$name")
        fi
      fi
    done
    if [[ ${#goLines[@]} -gt 0 ]]; then
      appendGoLines "${goLines[@]}"
    fi
    # It holds values that aren't public, even if nothing was added.
    chmod go-rwx "$envLocalPath"
    if [[ ${#goSaved[@]} -gt 0 ]]; then
      echo "Saved $(joinWithAnd "${goSaved[@]}"), which env/env.sh used to set, to $envLocalPath. Comment them out or delete them there if this machine doesn't need them"
    fi
    if [[ ${#goMissing[@]} -gt 0 && "$setUpBefore" == true ]]; then
      if [[ "${CODESPACES:-}" == true ]]; then
        echo "warning: env/env.sh no longer sets $(joinWithAnd "${goMissing[@]}"). If this codespace needs them, set them as Codespaces secrets, then restart it" >&2
      else
        echo "warning: env/env.sh no longer sets $(joinWithAnd "${goMissing[@]}"), which earlier versions set on every machine, and neither this shell nor this clone's history has them. If this machine needs them, copy them from another machine's ~/.config/dotfiles/env.local to $envLocalPath" >&2
      fi
    fi
    printf '%s\n' \
      "# The dotfiles installer kept this machine's Go module proxy settings, which env/env.sh used" \
      '# to set on every machine, in env.local, or listed their names there. It does that once, so' \
      '# it leaves them alone while this file is here. Delete this file to have it do that again.' \
      > "$goSettingsMarker" 2> /dev/null || true
  fi
fi

# So that nothing traced later prints a value
unset oldLines oldLine line value oldEnvSh goLines
if [[ "$traceWasOn" == true ]]; then
  set -x
fi
