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
if LC_ALL=C grep -q '/env/env\.sh' ~/.profile 2> /dev/null; then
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
  # Readable only by you, since it holds values that aren't public. Written with cat, since
  # GNU cp won't write through a link whose target doesn't exist yet. If it can't be created,
  # the rest says so.
  if mkdir -p "$(dirname "$envLocalPath")" 2> /dev/null &&
    (umask 077 && cat "$DOTFILESPATH/env/env.local.template" > "$envLocalPath") 2> /dev/null; then
    echo "Created $envLocalPath for this machine's environment variables. Set any this machine needs there"
  fi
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
# These read env.local in the C locale: in a UTF-8 one, macOS's grep doesn't match text that
# comes after a byte that isn't valid UTF-8.
# Whether a line that isn't a comment sets or unsets a variable, not only uses its value.
envLocalUses() { LC_ALL=C grep -qE "^([^#]*[^#A-Za-z0-9_\${])?$1([^A-Za-z0-9_]|\$)" "$envLocalPath" 2> /dev/null; }
# Whether env.local has the line this installer adds to list a name that has no value.
envLocalLists() { LC_ALL=C grep -qE "^# export $1=[[:space:]]*\$" "$envLocalPath" 2> /dev/null; }
# Whether env.local names a variable anywhere else, even in a comment, such as an export that
# you commented out: that's this machine's choice.
envLocalMentions() {
  LC_ALL=C awk -v name="$1" '
    $0 ~ "^# export " name "=[[:space:]]*$" { next }
    $0 ~ "(^|[^A-Za-z0-9_])" name "([^A-Za-z0-9_]|$)" { found = 1 }
    END { exit !found }' "$envLocalPath" 2> /dev/null
}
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
  if LC_ALL=C grep -qxF "${goHeading[0]}" "$envLocalPath"; then
    appendToEnvLocal "$@"
  else
    appendToEnvLocal '' "${goHeading[@]}" "$@"
  fi
}
# Runs git in this clone. The variables unset would have it use another repo.
gitHere() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_OBJECT_DIRECTORY GIT_TERMINAL_PROMPT=0 \
    git -C "$DOTFILESPATH" "$@"
}
# Prints NAME=value for each Go setting that the earlier env/env.sh set, from this clone's
# history: the newest commits come first, so a name's first removed line has its last value.
# Without git, in a shallow clone, or in one whose history was rewritten, there are none.
oldEnvShValues() {
  gitHere log --format= --patch --no-color --no-ext-diff --no-textconv \
    -G '^export (GOPROXY|GONOSUMDB)=' -- env/env.sh 2> /dev/null |
    LC_ALL=C awk '/^-export (GOPROXY|GONOSUMDB)=/ { line = substr($0, 9); name = substr(line, 1, index(line, "=") - 1); if (!(name in seen)) { seen[name] = 1; print line } }' ||
    true
}
# Copies ~/.profile to a new file next to it, readable only by you, since its settings may not
# be public, and prints the copy's path, even if it can't be written.
backUpProfile() {
  local backup=~/.profile.bak n=2
  while [[ -e "$backup" || -L "$backup" ]]; do
    backup=~/.profile.$n.bak
    n=$((n + 1))
  done
  printf '%s' "$backup"
  # Only a file that this created, never one that appeared since
  (umask 077 && set -C && : > "$backup") 2> /dev/null || return 1
  if ! cat ~/.profile 2> /dev/null > "$backup"; then
    rm -f "$backup"
    return 1
  fi
}
# Prints a warning, then any commands it gives, each on its own line. It also adds them to the
# ones that are printed again at the end of the run, which install.sh's output would otherwise
# scroll away. If that fails, such as on a full disk, the install goes on.
warnAgain() {
  local warning
  warning=$(printf 'warning: %s' "$1"; shift; if [[ $# -gt 0 ]]; then printf '\n    %s' "$@"; fi)
  printf '%s\n' "$warning" >&2
  if [[ -n "${DOTFILES_WARNINGS:-}" ]]; then
    { printf '%s\n' "$warning" >> "$DOTFILES_WARNINGS"; } 2> /dev/null || true
  fi
}
# The command that lets you read and change a file: it's not yours, or only its mode is wrong.
accessFix() {
  if [[ ! -O "$1" ]]; then printf '%s && ' "sudo chown \"\$(id -un)\" '$1'"; fi
  printf '%s' "chmod u+rw '$1'"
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
# Only the lines above it go: a line below it overrides env.local, so it stays. A line that
# moves overrides one of yours that stays above it, as env/env.sh's value did in the versions
# after those that wrote these lines. awk runs in the C locale, where macOS's awk doesn't stop
# at a byte that isn't valid UTF-8.
oldProfileLines="^export (AzureSubscriptionId='[0-9a-fA-F-]+'|GOPROXY=$goProxyShape|GONOSUMDB=$goNoSumDbShape|GOPRIVATE=|GONOPROXY=)\$"
oldLines=$(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
  awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"]' ~/.profile)

# Whether settings from earlier versions stay in ~/.profile.
oldLinesStay=false
if [[ ! -e "$envLocalPath" ]]; then
  warnAgain "couldn't create $envLocalPath, so this machine has no file for its own environment variables, or for the settings that earlier versions set, such as the Go module proxy settings. If it's a link, make the folder it points into; otherwise make $(dirname "$envLocalPath") a folder that you can write to. Then run:" "dotfiles update"
elif [[ ! -O "$envLocalPath" || ! -w "$envLocalPath" || ! -r "$envLocalPath" ]]; then
  # Such as one that a run with sudo left: it keeps what it has, and so does ~/.profile.
  if [[ -n "$oldLines" || ! -e "$goSettingsMarker" ]]; then
    warnAgain "you can't change $envLocalPath, so it doesn't have the settings that earlier versions set, such as the Go module proxy settings, and new shells may not get them. To fix that, run:" "$(accessFix "$envLocalPath")" "dotfiles update"
  fi
else
  if [[ -n "$oldLines" && ! -w ~/.profile ]]; then
    oldLinesStay=true
    warnAgain "your ~/.profile has settings that earlier versions added, but you can't change it, so they stay there. To fix that, run:" "$(accessFix "$HOME/.profile")" "dotfiles update"
  elif [[ -n "$oldLines" ]]; then
    newProfile=$(mktemp)
    OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
      awk 'loaded || $0 !~ ENVIRON["OLD_LINES"] { print } $0 == ENVIRON["LOAD_ENV"] { loaded = 1 }' ~/.profile > "$newProfile"
    # Such a line can be all there is between an if's then and fi, which can't be empty.
    if ! sh -n "$newProfile" 2> /dev/null && sh -n ~/.profile 2> /dev/null; then
      oldLinesStay=true
      # shellcheck disable=SC2207 # one word per line number
      lineNumbers=($(OLD_LINES="$oldProfileLines" LOAD_ENV="$loadEnvCommand" LC_ALL=C \
        awk '$0 == ENVIRON["LOAD_ENV"] { exit } $0 ~ ENVIRON["OLD_LINES"] { print NR }' ~/.profile))
      if [[ ${#lineNumbers[@]} -eq 1 ]]; then where="line"; else where="lines"; fi
      warnAgain "your ~/.profile has settings that earlier versions added, on $where $(joinWithAnd "${lineNumbers[@]}"), but removing them would leave a block there empty, so they stay. Move them to $envLocalPath yourself, or delete them if it has those settings already, and delete the block too if that leaves it empty"
    elif ! profileBackup=$(backUpProfile); then
      oldLinesStay=true
      warnAgain "your ~/.profile has settings that earlier versions added, but it couldn't be backed up to $profileBackup, so they stay there. Make room for it, or make your home folder writable by you, then run:" "dotfiles update"
    else
      for name in AzureSubscriptionId GOPROXY GONOSUMDB; do
        oldLine=$({ LC_ALL=C grep "^export $name=" <<< "$oldLines" || true; } | tail -n 1)
        if [[ -z "$oldLine" ]]; then
          continue
        elif envLocalUses "$name"; then
          # What env.local does with it wins, as it did before, such as an unset; keep this
          # value too, so it isn't lost.
          line="# $oldLine"
          message="Copied $name from ~/.profile to $envLocalPath, commented out, since $envLocalPath sets or unsets it already"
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
      # Into the file, not in its place, since it may be a link.
      if ! cat "$newProfile" > ~/.profile; then
        rm -f "$newProfile"
        echo "error: couldn't finish writing ~/.profile, so it may be cut short. Your copy from before is $profileBackup: once there's room, run: cat '$profileBackup' > ~/.profile" >&2
        exit 1
      fi
      echo "Removed the settings earlier versions added to ~/.profile. The file from before is kept in $profileBackup, which you can delete once new shells work"
    fi
    rm "$newProfile"
  fi

  # Once per machine, for each Go setting that env.local doesn't name yet, keep the value earlier
  # versions set: from the shell running the installer, if it loaded the earlier env/env.sh, or
  # else, on a machine set up before, from this clone's history. A machine whose shell has a
  # value of another shape, or neither, gets the name commented out, which doesn't count as
  # naming it the next time. After that, env.local is this machine's to change. A codespace gets
  # these from Codespaces secrets instead. A setting whose line stays in ~/.profile, which may be
  # in an if, still comes from there.
  if [[ ! -e "$goSettingsMarker" ]]; then
    goLines=()
    goSaved=()
    goMissing=()
    goShows=()
    oldEnvSh=''
    for name in GOPROXY GONOSUMDB; do
      if envLocalMentions "$name"; then
        continue
      elif [[ "$oldLinesStay" == true ]] && LC_ALL=C grep -q "^export $name=" <<< "$oldLines"; then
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
        if ! envLocalLists "$name"; then
          goLines+=("# export $name=")
        fi
        if [[ "$ownValue" != true ]]; then
          goMissing+=("$name")
          # In a codespace, the shell may have a value that isn't saved
          if [[ -n "${!name:-}" ]]; then goShows+=("$name"); fi
        fi
      fi
    done
    if [[ ${#goLines[@]} -gt 0 ]]; then
      appendGoLines "${goLines[@]}"
    fi
    # It holds values that aren't public, even if nothing was added.
    chmod go-rwx "$envLocalPath"
    if [[ ${#goSaved[@]} -gt 0 ]]; then
      echo "Saved $(joinWithAnd "${goSaved[@]}"), which env/env.sh used to set, to $envLocalPath. Comment them out there if this machine doesn't need them"
    fi
    if [[ ${#goMissing[@]} -gt 0 && "$setUpBefore" == true ]]; then
      if [[ "${CODESPACES:-}" == true ]]; then
        lost="env/env.sh no longer sets $(joinWithAnd "${goMissing[@]}"), so new terminals in this codespace don't have them, unless Codespaces secrets set them. If it needs them, set them as Codespaces secrets, then restart it"
        if [[ ${#goShows[@]} -gt 0 ]]; then
          # env, since PowerShell doesn't have them as $GOPROXY
          warnAgain "$lost. Before you restart it, this shows the values that this terminal still has:" \
            "env | grep -E '^($(IFS='|'; echo "${goShows[*]}"))='"
        else
          warnAgain "$lost"
        fi
      else
        lost="env/env.sh no longer sets $(joinWithAnd "${goMissing[@]}"), which earlier versions set on every machine, and neither this shell nor this clone's history has them. If this machine needs them, copy them from another machine's ~/.config/dotfiles/env.local to $envLocalPath"
        if [[ "$(gitHere rev-parse --is-shallow-repository 2> /dev/null)" == true ]]; then
          warnAgain "$lost. Or get this clone's whole history, which may have them, by running:" \
            "git -C '$DOTFILESPATH' fetch --unshallow && rm '$goSettingsMarker'" "dotfiles update"
        else
          warnAgain "$lost"
        fi
      fi
    fi
    # In a group, so that a failure to open the file doesn't print bash's own error.
    if ! { printf '%s\n' \
      "# The dotfiles installer kept this machine's Go module proxy settings, which env/env.sh used" \
      '# to set on every machine, in env.local or ~/.profile, or listed their names in env.local. It' \
      '# does that once, so it leaves them alone while this file is here. Delete this file to have it' \
      '# look again for the ones that env.local has no value for. It keeps any that you set or' \
      '# commented out there.' \
      > "$goSettingsMarker"; } 2> /dev/null; then
      warnAgain "couldn't write $goSettingsMarker, which records that this machine's Go module proxy settings are in env.local, so every update looks for them again, and adds back ones you delete there. To turn one off, comment out its line instead. To fix this, make $(dirname "$goSettingsMarker") and that file writable by you, then run:" "dotfiles update"
    fi
  fi
fi

# So that nothing traced later prints a value
unset oldLines oldLine line value oldEnvSh goLines
if [[ "$traceWasOn" == true ]]; then
  set -x
fi
