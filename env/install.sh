#!/usr/bin/env bash

# Sourced by install.sh. Sets up environment variables: env/env.sh in this repo holds
# the ones for every machine, and ~/.config/dotfiles/env.local the ones for this
# machine only. ~/.profile sources env/env.sh, which sources env.local, and the
# PowerShell profile reads both files.

envPath="$DOTFILESPATH/env/env.sh"
envLocalPath="$HOME/.config/dotfiles/env.local"

loadEnvCommand="if [ -r '$envPath' ]; then . '$envPath'; fi"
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

envLocalCreated=false
if [[ ! -e "$envLocalPath" ]]; then
  mkdir -p "$(dirname "$envLocalPath")"
  # Readable only by you, since it holds values that aren't public.
  (umask 077 && cp "$DOTFILESPATH/env/env.local.template" "$envLocalPath")
  echo "Created $envLocalPath for this machine's environment variables. Set any this machine needs there"
  envLocalCreated=true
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
  '# machine uses a private Go module proxy, and comment them out to turn them off. If you'
  '# delete them, the installer adds them back.'
)
envLocalSets() { grep -qE "^[[:space:]]*export[[:space:]]+$1=" "$envLocalPath" 2> /dev/null; }
envLocalMentions() { grep -qE "^[[:space:]]*(#[[:space:]]*)?export[[:space:]]+$1=" "$envLocalPath" 2> /dev/null; }
# Adds each argument to env.local as a line.
appendToEnvLocal() {
  # It holds values that aren't public, so make it readable only by you, as a new one is.
  chmod go-rwx "$envLocalPath"
  if [[ -s "$envLocalPath" && -n "$(tail -c 1 "$envLocalPath")" ]]; then
    echo >> "$envLocalPath"  # the last line has no newline
  fi
  printf '%s\n' "$@" >> "$envLocalPath"
}
# Adds Go settings to env.local, below the heading that says how to turn them on and off.
appendGoLines() {
  if grep -qxF "${goHeading[0]}" "$envLocalPath"; then
    appendToEnvLocal "$@"
  else
    appendToEnvLocal '' "${goHeading[@]}" "$@"
  fi
}
# Prints the value the earlier env/env.sh gave a variable, from this clone's history, if it has
# the given shape. Without git, in a shallow clone, or in one whose history was rewritten,
# there's none. The variables unset would read another repo's history.
oldEnvShValue() {
  local value
  value=$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY GIT_TERMINAL_PROMPT=0 \
    git -C "$DOTFILESPATH" log --format= --patch --no-color --no-ext-diff --no-textconv -G "^export $1=" -- env/env.sh 2> /dev/null |
    sed -n "s/^-export $1=//p" | head -n 1) || true
  value=${value#\'}
  value=${value%\'}
  if [[ "$value" =~ ^${2}$ ]]; then
    printf '%s' "$value"
  fi
}

# Earlier versions also appended settings to ~/.profile one by one, above the line that
# sources env/env.sh. env.local comes after them, so moving them there keeps their effect.
# Only the lines above it go: a line below it overrides env.local, so it stays.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=$goProxyShape|GONOSUMDB=$goNoSumDbShape|GOPRIVATE=|GONOPROXY=)\$"
oldLines=$(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" \
  awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"]' ~/.profile)

if [[ ! -O "$envLocalPath" || ! -w "$envLocalPath" || ! -r "$envLocalPath" ]]; then
  # Such as one that a run with sudo left: it keeps what it has, and so does ~/.profile.
  if [[ -n "$oldLines" ]] || ! envLocalMentions GOPROXY || ! envLocalMentions GONOSUMDB; then
    echo "note: you can't change $envLocalPath, so the settings that earlier versions set weren't moved to it. Make it yours, then run the installer again" >&2
  fi
else
  if [[ -n "$oldLines" ]]; then
    newProfile=$(mktemp)
    OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" \
      awk 'loaded || $0 !~ ENVIRON["OLD_LINES"] { print } $0 == ENVIRON["LOAD_ENV"] { loaded = 1 }' ~/.profile > "$newProfile"
    # Such a line can be all there is between an if's then and fi, which can't be empty.
    if ! sh -n "$newProfile" 2> /dev/null && sh -n ~/.profile 2> /dev/null; then
      lineNumbers=$(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" \
        awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"] { printf " %d", NR }' ~/.profile)
      echo "note: lines$lineNumbers of ~/.profile are settings that earlier versions added, but removing them would leave a block there empty. Move them to $envLocalPath yourself" >&2
    else
      for name in AzureSubscriptionId GOPROXY GONOSUMDB; do
        oldLine=$({ grep "^export $name=" <<< "$oldLines" || true; } | tail -n 1)
        if [[ -z "$oldLine" ]]; then
          continue
        elif envLocalSets "$name"; then
          # env.local's own value wins, as it did before; keep this one too, so it isn't lost.
          line="# $oldLine"
          echo "Copied $name from ~/.profile to $envLocalPath, commented out, since $envLocalPath sets it already"
        else
          line=$oldLine
          echo "Moved $name from ~/.profile to $envLocalPath"
        fi
        if [[ "$name" == AzureSubscriptionId ]]; then
          appendToEnvLocal "$line"
        else
          appendGoLines "$line"
        fi
      done
      cat "$newProfile" > ~/.profile
      echo "Removed the settings earlier versions added to ~/.profile"
    fi
    rm "$newProfile"
  fi

  # Once per machine, for each Go setting that env.local doesn't name yet, set or commented out,
  # keep the value earlier versions set: from the shell running the installer, if it loaded the
  # earlier env/env.sh, or else, on a machine set up before, from this clone's history. Without
  # either, list the name, commented out. From then on, env.local is this machine's choice, so
  # a line you comment out stays that way. A codespace gets these from Codespaces secrets.
  goLines=()
  goMissing=''
  for name in GOPROXY GONOSUMDB; do
    if envLocalMentions "$name"; then
      continue
    fi
    case "$name" in
      GOPROXY) shape=$goProxyShape ;;
      GONOSUMDB) shape=$goNoSumDbShape ;;
    esac
    value=''
    if [[ "${CODESPACES:-}" != true ]]; then
      value=${!name:-}
      if [[ ! "$value" =~ ^${shape}$ ]]; then
        value=''
        if [[ "$envLocalCreated" != true ]]; then
          value=$(oldEnvShValue "$name" "$shape")
        fi
      fi
    fi
    if [[ -n "$value" ]]; then
      goLines+=("export $name='$value'")
      echo "Saved $name, which env/env.sh used to set, to $envLocalPath. Comment it out there if this machine doesn't need it"
    else
      goLines+=("# export $name=")
      goMissing="$goMissing $name"
    fi
  done
  if [[ ${#goLines[@]} -gt 0 ]]; then
    appendGoLines "${goLines[@]}"
    if [[ -n "$goMissing" && "$envLocalCreated" != true ]]; then
      if [[ "${CODESPACES:-}" == true ]]; then
        echo "note: env/env.sh no longer sets$goMissing. If this codespace needs them, set them as Codespaces secrets, then restart it" >&2
      else
        echo "note: env/env.sh no longer sets$goMissing, which earlier versions set on every machine, and neither this shell nor this clone's history has them. If this machine needs them, copy them from another machine's ~/.config/dotfiles/env.local to $envLocalPath" >&2
      fi
    fi
  fi
fi

if [[ "$traceWasOn" == true ]]; then
  set -x
fi
