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
  echo "Created $envLocalPath for this machine's environment variables, such as a private Go module proxy. Edit it to set them"
  envLocalCreated=true
fi

# Earlier versions set the Go module proxy settings on every machine: in ~/.profile, then in
# env/env.sh. They're internal, so this public repo no longer has them, and each machine keeps
# its own in env.local. These match the values those versions set, without naming them.
goProxyShape='https://[A-Za-z0-9.:_/-]+/mod,https://proxy\.golang\.org/,direct'
goNoSumDbShape='github\.com/[A-Za-z0-9_.-]+/\*'
envLocalSets() { grep -qE "^[[:space:]]*export[[:space:]]+$1=" "$envLocalPath"; }
envLocalMentions() { grep -qE "^[[:space:]]*(#[[:space:]]*)?export[[:space:]]+$1=" "$envLocalPath"; }
# Adds each argument to env.local as a line.
appendToEnvLocal() {
  # It holds values that aren't public, so make it readable only by you, as a new one is.
  chmod go-rwx "$envLocalPath"
  if [[ -s "$envLocalPath" && -n "$(tail -c 1 "$envLocalPath")" ]]; then
    echo >> "$envLocalPath"  # the last line has no newline
  fi
  printf '%s\n' "$@" >> "$envLocalPath"
}

# Earlier versions also appended settings to ~/.profile one by one, above the line that
# sources env/env.sh. env.local comes after them, so moving them there keeps their effect.
# Only the lines above it go: a line below it overrides env.local, so it stays.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=$goProxyShape|GONOSUMDB=$goNoSumDbShape|GOPRIVATE=|GONOPROXY=)\$"
oldLines=$(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" \
  awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"]' ~/.profile)
if [[ -n "$oldLines" ]]; then
  newProfile=$(mktemp)
  OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" \
    awk 'loaded || $0 !~ ENVIRON["OLD_LINES"] { print } $0 == ENVIRON["LOAD_ENV"] { loaded = 1 }' ~/.profile > "$newProfile"
  # Such a line can be all there is between an if's then and fi, which can't be empty.
  if ! sh -n "$newProfile" 2> /dev/null && sh -n ~/.profile 2> /dev/null; then
    echo "note: ~/.profile has settings that earlier versions added, but removing them would break it; move them to $envLocalPath yourself" >&2
  else
    if grep -q '^export AzureSubscriptionId=' <<< "$oldLines" && ! grep -qE "^export AzureSubscriptionId=." "$envLocalPath"; then
      echo "note: AzureSubscriptionId is no longer set in ~/.profile; set it in $envLocalPath" >&2
    fi
    for name in GOPROXY GONOSUMDB; do
      oldLine=$({ grep "^export $name=" <<< "$oldLines" || true; } | tail -n 1)
      if [[ -z "$oldLine" ]]; then
        continue
      elif envLocalSets "$name"; then
        # env.local's own value wins, as it did before; keep this one too, so it isn't lost.
        appendToEnvLocal "# $oldLine"
        echo "Copied $name from ~/.profile to $envLocalPath, commented out, since $envLocalPath sets it already"
      else
        appendToEnvLocal "$oldLine"
        echo "Moved $name from ~/.profile to $envLocalPath"
      fi
    done
    cat "$newProfile" > ~/.profile
    echo "Removed the settings earlier versions added to ~/.profile"
  fi
  rm "$newProfile"
fi

# Once per machine, for each Go setting that env.local doesn't name yet, set or commented out:
# keep the value earlier versions set, which `dotfiles update` still has, from the shell that
# loaded the earlier env/env.sh, or else list the name. From then on, env.local is this
# machine's choice, so a line you comment out stays that way. A codespace gets these from
# Codespaces secrets instead.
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
  value=${!name:-}
  if [[ "${CODESPACES:-}" != true && "$value" =~ ^${shape}$ ]]; then
    goLines+=("export $name='$value'")
    echo "Saved $name from this shell to $envLocalPath, since env/env.sh no longer sets it. Comment it out there if this machine doesn't need it"
  else
    goLines+=("# export $name=")
    goMissing="$goMissing $name"
  fi
done
if [[ ${#goLines[@]} -gt 0 ]]; then
  appendToEnvLocal '' '# Go module proxy settings. To turn them off, comment them out; if you delete them, the installer adds them back.' "${goLines[@]}"
  if [[ -n "$goMissing" && "$envLocalCreated" != true ]]; then
    where=$envLocalPath
    if [[ "${CODESPACES:-}" == true ]]; then where="Codespaces secrets"; fi
    echo "note: env/env.sh no longer sets$goMissing, which earlier versions set on every machine. If this machine needs them, set them in $where" >&2
  fi
fi
