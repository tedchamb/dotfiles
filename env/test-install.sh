#!/usr/bin/env bash

# Tests env/install.sh, and env/install.ps1 where PowerShell 7 is installed, in throwaway homes:
# env.local, the move of earlier versions' settings out of ~/.profile, and keeping, once, the
# Go settings that env/env.sh used to set. The values are made up, in the shape those versions
# wrote, and so is the history they come from.

set -euo pipefail

checkout=$(cd "$(dirname "$0")/.." && pwd -P)
tempDir=$(mktemp -d)
tempDir=$(cd "$tempDir" && pwd -P)
psChecks=''
# Waits for the PowerShell checks, if they're running, and shows why they failed if they did.
finishPowerShell() {
  local status=0
  if [[ -z "$psChecks" ]]; then return 0; fi
  wait "$psChecks" || status=$?
  psChecks=''
  if [[ "$status" != 0 ]]; then
    echo "error: env/install.ps1's checks failed:" >&2
    cat "$tempDir/ps.log" >&2
  fi
  return "$status"
}
cleanUp() {
  # They use the folder until they finish.
  finishPowerShell || true
  # Some checks make a folder read-only, which rm couldn't empty if one of them failed.
  chmod -R u+rwX "$tempDir"
  rm -rf "$tempDir"
}
trap cleanUp EXIT
unset GOPROXY GONOSUMDB CODESPACES XDG_CONFIG_HOME DOTFILESPATH GIT_DIR GIT_WORK_TREE
export OMARCHY_PATH="$tempDir/no-omarchy"
goProxy='https://goproxy.example.test/mod,https://proxy.golang.org/,direct'
goNoSumDb='github.com/example/*'
oldEnvLocal='# An env.local from before env/env.sh dropped the Go settings'

# Repos with this repo's env and lib folders: "old" has an earlier env/env.sh that set the Go
# settings in its history, as a clone of this repo does, and "plain" doesn't.
commitAll() {
  git -C "$1" add -A
  git -C "$1" -c user.name=test -c user.email=test@example.test -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null commit -q -m "$2"
}
for name in plain old; do
  mkdir -p "$tempDir/$name/env"
  git -c init.defaultBranch=main init -q "$tempDir/$name"
  if [[ "$name" == old ]]; then
    printf '%s\n' "export GOPROXY='$goProxy'" 'export GOPRIVATE=' "export GONOSUMDB='$goNoSumDb'" > "$tempDir/$name/env/env.sh"
    commitAll "$tempDir/$name" 'Set the Go settings'
  fi
  cp -R "$checkout/env" "$checkout/lib" "$tempDir/$name/"
  commitAll "$tempDir/$name" 'Drop the Go settings'
done
# Makes one of them the dotfiles repo.
useRepo() {
  repo="$tempDir/$1"
  loadEnv="if [ -r '$repo/env/env.sh' ]; then . '$repo/env/env.sh'; fi"
}

# Starts a new home with the given ~/.profile, and optionally an env.local.
newHome() {
  export HOME="$tempDir/home-$1"
  mkdir -p "$HOME/.config/dotfiles"
  cat > "$HOME/.profile"
  envLocal="$HOME/.config/dotfiles/env.local"
  marker="$HOME/.config/dotfiles/go-settings-moved"
  if [[ -n "${2:-}" ]]; then printf '%s\n' "$2" > "$envLocal"; fi
}
# Runs env/install.sh as install.sh does: traced, with set -e but not -u or pipefail. -e
# runs it without the trace.
sourceInstall() {
  (export DOTFILESPATH="$repo"; set +ux +o pipefail; set "${1:--ex}"
    source "$repo/lib/system-packages.sh"; source "$repo/env/install.sh"; : after) > "$HOME/out" 2> "$HOME/trace"
}
# Runs it, and checks that it finishes. Its warnings go to err, and its trace, which mustn't
# show the values, to trace. A command after it shows that the trace is back on.
runInstall() {
  DOTFILES_WARNINGS="$HOME/warnings"
  rm -f "$DOTFILES_WARNINGS"
  touch "$DOTFILES_WARNINGS"
  export DOTFILES_WARNINGS
  sourceInstall
  grep -v '^+' "$HOME/trace" > "$HOME/err" || true
  grep -qx '+ : after' "$HOME/trace"
  fails grep -qF -e goproxy.example.test -e github.com/example -e 00000000-0000 "$HOME/trace"
  # Each warning is kept, with its commands, to print again at the end
  { grep -E '^(warning: |    )' "$HOME/err" || true; } | cmp - "$DOTFILES_WARNINGS"
}
# Checks the commands that the last warning gives, one on each line.
givesCommands() { printf '    %s\n' "$@" | cmp - <(grep '^    ' "$HOME/err"); }
# What a new login shell gets for a variable.
loginValue() { env -i HOME="$HOME" PATH=/usr/bin:/bin sh -c ". ~/.profile; printf '%s' \"\${$1-}\""; }
# Runs the installer again, with runInstall or the given command, and checks that it changes
# nothing and says nothing.
checkRerun() {
  if [[ $# -eq 0 ]]; then set -- runInstall; fi
  cp "$HOME/.profile" "$HOME/profile.before"
  cp "$envLocal" "$HOME/env.local.before"
  "$@"
  cmp "$HOME/.profile" "$HOME/profile.before"
  cmp "$envLocal" "$HOME/env.local.before"
  test ! -s "$HOME/out"
  test ! -s "$HOME/err"
}
isPrivate() { test -n "$(find "$envLocal" -perm 600)"; }
headings() { grep -c '^# Go module proxy settings, which env/env.sh used to set' "$envLocal"; }
fails() { if "$@"; then return 1; fi; }

# env/install.ps1's checks, which run at the same time as env/install.sh's, since starting
# PowerShell for each takes most of their time.
checkPowerShell() {
  # The checks say nothing when they fail, so say which one did, and what PowerShell wrote.
  set -E
  trap 'echo "failed: $BASH_COMMAND"; tail -n 20 "$HOME/out"' ERR
  useRepo plain
  # env/install.ps1, as install.ps1 runs it, in a session with the given variables.
  runPs() {
    env -u GOPROXY -u GONOSUMDB -u DOTFILESPATH "$@" pwsh -NoLogo -NoProfile -NonInteractive \
      -File "$repo/env/install.ps1" -HomePath "$HOME" > "$HOME/out" 2>&1
  }
  newHome ps-new <<< ''
  rm -f "$envLocal"
  runPs
  grep -qx '# export GOPROXY=' "$envLocal"
  test "$(headings)" = 1
  fails grep -q WARNING "$HOME/out"
  checkRerun runPs
  # Deleting the marker has it look again for a name that env.local only lists, which it doesn't
  # list twice if there's still no value.
  rm "$marker"
  checkRerun runPs
  rm "$marker"
  sed -i.bak 's|^# export GONOSUMDB=$|# export GONOSUMDB=mine|' "$envLocal"
  runPs GOPROXY="$goProxy" GONOSUMDB="$goNoSumDb"
  grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
  test "$(grep GONOSUMDB "$envLocal")" = '# export GONOSUMDB=mine'

  # A marker that can't be written gives its own warning, without PowerShell's raw error, and
  # the settings are still saved, once.
  if [[ "$(id -u)" != 0 ]]; then
    newHome ps-no-marker "$oldEnvLocal" <<< ''
    chmod 555 "$HOME/.config/dotfiles"
    for _ in 1 2; do
      runPs GOPROXY="$goProxy" GONOSUMDB="$goNoSumDb"
      test "$(grep -c '^export GO' "$envLocal")" = 2
      grep -qF "Couldn't write $marker" "$HOME/out"
      fails grep -q -e "Couldn't change" -e 'Exception calling' "$HOME/out"
    done
    chmod 755 "$HOME/.config/dotfiles"
  fi

  # From the session, once: a line you comment out stays that way.
  newHome ps-session "$oldEnvLocal" <<< ''
  runPs GOPROXY="$goProxy" GONOSUMDB="$goNoSumDb"
  grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
  grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
  sed -i.bak "s|^export GOPROXY=|# export GOPROXY=|" "$envLocal"
  checkRerun runPs GOPROXY="$goProxy" GONOSUMDB="$goNoSumDb"

  # From the clone's history, on a machine set up before: one whose session loaded the
  # dotfiles profile, which sets DOTFILESPATH. Not on a new machine, even with an env.local.
  useRepo old
  newHome ps-history <<< ''
  rm -f "$envLocal"
  runPs DOTFILESPATH="$repo"
  grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
  grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
  # Git variables that name another repo don't change whose history it reads.
  newHome ps-history-git "$oldEnvLocal" <<< ''
  runPs DOTFILESPATH="$repo" GIT_DIR="$tempDir/plain/.git" GIT_WORK_TREE="$tempDir/plain"
  grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
  newHome ps-history-new "$oldEnvLocal" <<< ''
  runPs
  grep -qx '# export GOPROXY=' "$envLocal"
  # After that, env.local is yours: deleting the Go lines doesn't bring them back.
  sed -i.bak -E '/GOPROXY|GONOSUMDB|Go module proxy|private Go module/d' "$envLocal"
  fails grep -q GO "$envLocal"
  checkRerun runPs DOTFILESPATH="$repo"
  useRepo plain

  # Without either, the names go in commented out, with a warning.
  newHome ps-lost "$oldEnvLocal" <<< ''
  runPs DOTFILESPATH="$repo"
  grep -qx '# export GOPROXY=' "$envLocal"
  grep -q "neither this session nor this clone's history has them" "$HOME/out"

  # A UTF-16 env.local with CRLF line endings, as Windows PowerShell 5.1 writes, keeps both.
  newHome ps-utf16 <<< ''
  pwsh -NoLogo -NoProfile -NonInteractive -Command "[IO.File]::WriteAllText('$envLocal', \"export FOO=1\`r\`n\", [Text.Encoding]::Unicode)"
  runPs GOPROXY="$goProxy" GONOSUMDB="$goNoSumDb"
  test "$(head -c 2 "$envLocal" | od -An -tx1 | tr -d ' \n')" = fffe
  iconv -f UTF-16 -t UTF-8 "$envLocal" > "$HOME/decoded"
  test "$(grep -c $'\r$' "$HOME/decoded")" = "$(wc -l < "$HOME/decoded" | tr -d ' ')"
  tr -d '\r' < "$HOME/decoded" > "$HOME/decoded-lf"
  grep -qx 'export FOO=1' "$HOME/decoded-lf"
  grep -qxF "export GOPROXY='$goProxy'" "$HOME/decoded-lf"
  checkRerun runPs
}
if command -v pwsh > /dev/null; then
  checkPowerShell > "$tempDir/ps.log" 2>&1 &
  psChecks=$!
fi

# A new machine: env.local lists the names under the heading, is readable only by you, and
# sets nothing, without a warning, even with a clone whose history has the old values.
useRepo old
newHome new <<< '#!/usr/bin/env sh'
runInstall
grep -qxF "$loadEnv" "$HOME/.profile"
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
test "$(headings)" = 1
isPrivate
test ! -s "$HOME/err"
test -z "$(loginValue GOPROXY)"
test -s "$marker"
checkRerun
# After that, env.local is yours: deleting the Go lines doesn't bring them back. Deleting the
# marker has the installer look again, now on a machine set up before.
sed -i.bak -E '/GOPROXY|GONOSUMDB|Go module proxy|private Go module/d' "$envLocal"
fails grep -q GO "$envLocal"
checkRerun
rm "$marker"
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"

# A shell without the trace doesn't get it turned on.
newHome no-trace <<< '#!/usr/bin/env sh'
sourceInstall -e
fails grep -qx '+ : after' "$HOME/trace"

# Deleting only the marker has it look again too, for a name that env.local only lists, but not
# for one that you set or commented out. A name that still has no value isn't listed twice.
useRepo plain
newHome look-again "$oldEnvLocal" <<< "$loadEnv"
runInstall
rm "$marker"
runInstall
test "$(grep -c GOPROXY "$envLocal")" = 1
grep -q '^warning: env/env.sh no longer sets GOPROXY and GONOSUMDB,' "$HOME/err"
rm "$marker"
sed -i.bak 's|^# export GONOSUMDB=$|# export GONOSUMDB=mine|' "$envLocal"
useRepo old
# The same setup, in the clone that has the history
echo "$loadEnv" > "$HOME/.profile"
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
test "$(grep GONOSUMDB "$envLocal")" = '# export GONOSUMDB=mine'
test ! -s "$HOME/err"
test "$(loginValue GOPROXY)" = "$goProxy"
useRepo plain

# Earlier versions' lines above the line that sources env/env.sh move to env.local. Lines you
# wrote yourself, and lines below that one, which override env.local, stay.
newHome old <<EOF
export KEEP_ME=1
export AzureSubscriptionId='00000000-0000-0000-0000-000000000000'
export GOPROXY=$goProxy
export GOPRIVATE=
export GONOPROXY=
export GONOSUMDB=$goNoSumDb
export GOPROXY=https://own.example.test  # mine
export GOPRIVATE=example.test/private
$loadEnv
export GONOSUMDB=$goNoSumDb
EOF
cp "$HOME/.profile" "$HOME/profile.first"
runInstall
grep -qxF "export AzureSubscriptionId='00000000-0000-0000-0000-000000000000'" "$envLocal"
grep -qxF "export GOPROXY=$goProxy" "$envLocal"
grep -qxF "export GONOSUMDB=$goNoSumDb" "$envLocal"
test "$(headings)" = 1
grep -qx "Moved GOPROXY from ~/.profile to $envLocal" "$HOME/out"
grep -qx "Moved AzureSubscriptionId from ~/.profile to $envLocal" "$HOME/out"
test ! -s "$HOME/err"
cat > "$HOME/expected" <<EOF
export KEEP_ME=1
export GOPROXY=https://own.example.test  # mine
export GOPRIVATE=example.test/private
$loadEnv
export GONOSUMDB=$goNoSumDb
EOF
cmp "$HOME/.profile" "$HOME/expected"
# The file from before is kept, readable only by you.
cmp "$HOME/.profile.bak" "$HOME/profile.first"
test -n "$(find "$HOME/.profile.bak" -perm 600)"
grep -qF "is kept in $HOME/.profile.bak," "$HOME/out"
test "$(loginValue GOPROXY)" = "$goProxy"
test "$(loginValue AzureSubscriptionId)" = 00000000-0000-0000-0000-000000000000
checkRerun

# If env.local sets a name already, even to nothing, its value still wins, and the old line
# goes in commented out. An env.local without a newline at its end gets one, and becomes
# readable only by you.
newHome preset <<EOF
export GOPROXY=$goProxy
export GONOSUMDB=$goNoSumDb
EOF
printf 'export GOPROXY=' > "$envLocal"
chmod 644 "$envLocal"
runInstall
test "$(grep -c '^export GOPROXY=' "$envLocal")" = 1
grep -qxF "# export GOPROXY=$goProxy" "$envLocal"
grep -qxF "export GONOSUMDB=$goNoSumDb" "$envLocal"
test "$(headings)" = 1
isPrivate
fails grep -q '^export GO' "$HOME/.profile"
test -z "$(loginValue GOPROXY)"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"

# So does an unset, or a value that's exported on another line, but not a comment, or a line that
# only uses the value.
newHome unset-old "$(printf '%s\n' 'GOPROXY=direct' 'export GOPROXY' 'unset GONOSUMDB' '# AzureSubscriptionId goes here' "export COPY=\"\$AzureSubscriptionId\${AzureSubscriptionId}\"")" <<EOF
export AzureSubscriptionId='00000000-0000-0000-0000-000000000000'
export GOPROXY=$goProxy
export GONOSUMDB=$goNoSumDb
$loadEnv
EOF
echo mine > "$HOME/.profile.bak"
runInstall
grep -qxF "# export GOPROXY=$goProxy" "$envLocal"
grep -qxF "# export GONOSUMDB=$goNoSumDb" "$envLocal"
test "$(loginValue GOPROXY)" = direct
test -z "$(loginValue GONOSUMDB)"
test "$(loginValue AzureSubscriptionId)" = 00000000-0000-0000-0000-000000000000
# A backup that's there already is kept.
test "$(cat "$HOME/.profile.bak")" = mine
grep -qxF "export GOPROXY=$goProxy" "$HOME/.profile.2.bak"

# A ~/.profile that can't be backed up stays as it is, and one that can't be written to the end
# stops the install, and says where the copy is.
newHome write-fails <<EOF
export GOPROXY=$goProxy
$loadEnv
EOF
cp "$HOME/.profile" "$HOME/profile.before"
# Fails to write ~/.profile, or its backup, as a full disk would.
cat() {
  if [[ $# -eq 1 && "$failOn" == backup && "$1" == "$HOME/.profile" ]] ||
    [[ $# -eq 1 && "$failOn" == profile && "$1" != "$HOME"/* && "$1" != "$repo"/* ]]; then
    printf 'cut sh'
    return 1
  fi
  command cat "$@"
}
failOn=backup
GONOSUMDB=$goNoSumDb runInstall
cmp "$HOME/.profile" "$HOME/profile.before"
test ! -e "$HOME/.profile.bak"
grep -qF "couldn't be backed up to $HOME/.profile.bak" "$HOME/err"
fails grep -q GOPROXY "$envLocal"
grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
failOn=profile
fails sourceInstall
unset -f cat
grep -q "^error: couldn't finish writing ~/.profile" "$HOME/trace"
cmp "$HOME/.profile.bak" "$HOME/profile.before"

# Removing an earlier version's line mustn't leave an if with nothing in it: ~/.profile stays,
# and a note says which lines to move.
newHome block <<EOF
if [ -n "\${WORK:-}" ]; then
export GOPROXY=$goProxy
fi
$loadEnv
EOF
cp "$HOME/.profile" "$HOME/profile.before"
# The shell has the value that the block set, which mustn't go in env.local, where it would
# always apply. A setting that isn't in the block does.
GOPROXY=$goProxy GONOSUMDB=$goNoSumDb runInstall
cmp "$HOME/.profile" "$HOME/profile.before"
grep -q '^warning: your ~/.profile has settings that earlier versions added, on line 2, but' "$HOME/err"
fails grep -q GOPROXY "$envLocal"
grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"

# A ~/.profile you can't change keeps them too, with a warning, and env.local stays as it is.
if [[ "$(id -u)" != 0 ]]; then
  newHome readonly-profile "$oldEnvLocal" <<EOF
export GOPROXY=$goProxy
$loadEnv
EOF
  echo 'unset GONOSUMDB' >> "$envLocal"
  cp "$envLocal" "$HOME/env.local.before"
  chmod 444 "$HOME/.profile"
  GOPROXY=$goProxy runInstall
  cmp "$envLocal" "$HOME/env.local.before"
  grep -q "^warning: your ~/.profile has settings that earlier versions added, but you can't change it" "$HOME/err"
  givesCommands "chmod u+rw '$HOME/.profile'" 'dotfiles update'
  chmod 644 "$HOME/.profile"
fi

# A byte that isn't valid UTF-8 in ~/.profile, in a UTF-8 locale, doesn't stop the install.
newHome latin1 <<EOF
# caf$(printf '\351')
export GOPROXY=$goProxy
$loadEnv
EOF
LC_ALL='' LANG=en_US.UTF-8 LC_CTYPE=UTF-8 runInstall
grep -qxF "export GOPROXY=$goProxy" "$envLocal"
# In the C locale, where macOS's grep takes that byte in a pattern
LC_ALL=C grep -q "^# caf$(printf '\351')\$" "$HOME/.profile"

# Nor does one in env.local hide what comes after it on the line, which is this machine's choice.
newHome latin1-local "$(printf '# caf\351 GOPROXY=x\nexport CAFE=caf\351 GONOSUMDB=x')" <<EOF
export GONOSUMDB=$goNoSumDb
$loadEnv
EOF
LC_ALL='' LANG=en_US.UTF-8 LC_CTYPE=UTF-8 GOPROXY=$goProxy runInstall
LC_ALL=C grep -qxF "# export GONOSUMDB=$goNoSumDb" "$envLocal"
fails env LC_ALL=C grep -q '^export GO' "$envLocal"
test ! -s "$HOME/err"

# A machine that got the settings from env/env.sh keeps them, once, from the shell that runs
# the installer. A line you comment out stays that way, even if the shell still has the value.
newHome migrated "$oldEnvLocal" <<< "$loadEnv"
chmod 644 "$envLocal"
export GOPROXY=$goProxy GONOSUMDB=$goNoSumDb
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
grep -qx "Saved GOPROXY and GONOSUMDB, which env/env.sh used to set, to $envLocal. .*" "$HOME/out"
isPrivate
unset GOPROXY GONOSUMDB
test "$(loginValue GOPROXY)" = "$goProxy"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"
export GOPROXY=$goProxy GONOSUMDB=$goNoSumDb
checkRerun
sed -i.bak "s|^export GOPROXY=|# export GOPROXY=|" "$envLocal"
checkRerun
unset GOPROXY GONOSUMDB
test -z "$(loginValue GOPROXY)"

# A machine set up before, whose shell doesn't have them, such as one that pulled this repo
# without running the installer, gets them from the clone's history. A new machine doesn't,
# and neither does a codespace, which gets a note about Codespaces secrets.
useRepo old
newHome history "$oldEnvLocal" <<< "$loadEnv"
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
grep -qx "Saved GOPROXY and GONOSUMDB, which env/env.sh used to set, to $envLocal. .*" "$HOME/out"
test ! -s "$HOME/err"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"
checkRerun
# Git variables that name another repo, as in a git hook, don't change whose history it reads.
newHome history-git "$oldEnvLocal" <<< "$loadEnv"
GIT_DIR="$tempDir/plain/.git" GIT_WORK_TREE="$tempDir/plain" runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
newHome history-new '# An env.local made by hand before the first install' <<< '#!/usr/bin/env sh'
runInstall
grep -qx '# export GOPROXY=' "$envLocal"
test ! -s "$HOME/err"
newHome codespace "$oldEnvLocal" <<< "$loadEnv"
CODESPACES=true GOPROXY=$goProxy GONOSUMDB=$goNoSumDb runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
grep -q "don't have them, unless Codespaces secrets set them\..* Before you restart it, " "$HOME/err"
givesCommands "env | grep -E '^(GOPROXY|GONOSUMDB)='"
newHome codespace-none "$oldEnvLocal" <<< "$loadEnv"
CODESPACES=true runInstall
grep -q 'set them as Codespaces secrets, then restart it$' "$HOME/err"

# Without either, the names go in commented out, with a warning, once.
useRepo plain
newHome lost "$oldEnvLocal" <<< "$loadEnv"
runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
grep -qx "warning: env/env.sh no longer sets GOPROXY and GONOSUMDB, which earlier versions set on every machine, and neither this shell nor this clone's history has them. .*" "$HOME/err"
fails grep -q unshallow "$HOME/err"
checkRerun

# A shallow clone, whose history may have them, gets the command that fetches the rest, and it
# works, in a linked worktree too.
git clone -q --depth 1 "file://$tempDir/old" "$tempDir/shallow-clone"
git -C "$tempDir/shallow-clone" worktree add -q "$tempDir/linked"
useRepo linked
newHome shallow "$oldEnvLocal" <<< "$loadEnv"
runInstall
givesCommands "git -C '$repo' fetch --unshallow && rm '$marker'" 'dotfiles update'
git -C "$repo" fetch -q --unshallow
rm "$marker"
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
useRepo plain

# A machine whose shell has values of another shape sets its own, so it doesn't get the old
# ones from history, and isn't warned. Nor is one whose env.local names them in any way.
useRepo old
newHome other "$oldEnvLocal" <<< "$loadEnv"
GOPROXY=direct GONOSUMDB='*' runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
test ! -s "$HOME/err"
newHome unset "$(printf '%s\n' "$oldEnvLocal" 'unset GOPROXY GONOSUMDB')" <<< "$loadEnv"
cp "$envLocal" "$HOME/env.local.before"
runInstall
cmp "$envLocal" "$HOME/env.local.before"
test ! -s "$HOME/err"
useRepo plain

# An env.local you can't change keeps what it has, with a note, and the install goes on.
if [[ "$(id -u)" != 0 ]]; then
  newHome readonly "$oldEnvLocal" <<< "$loadEnv"
  chmod 400 "$envLocal"
  cp "$envLocal" "$HOME/env.local.before"
  GOPROXY=$goProxy GONOSUMDB=$goNoSumDb runInstall
  cmp "$envLocal" "$HOME/env.local.before"
  grep -q "^warning: you can't change $envLocal" "$HOME/err"
  # The command it gives fits what's wrong: this one is yours, but a link to a system file isn't.
  givesCommands "chmod u+rw '$envLocal'" 'dotfiles update'
  newHome not-yours <<< "$loadEnv"
  ln -s /etc/hosts "$envLocal"
  runInstall
  givesCommands "sudo chown \"\$(id -un)\" '$envLocal' && chmod u+rw '$envLocal'" 'dotfiles update'

  # A marker that can't be written gives one clear warning. The names in env.local aren't added
  # again, but ones you delete are.
  newHome no-marker "$oldEnvLocal" <<< "$loadEnv"
  chmod 555 "$HOME/.config/dotfiles"
  for _ in 1 2; do
    GOPROXY=$goProxy GONOSUMDB=$goNoSumDb runInstall
    test "$(grep -c '^export GO' "$envLocal")" = 2
    test "$(wc -l < "$HOME/err")" -eq 2
    grep -qF "warning: couldn't write $marker," "$HOME/err"
    givesCommands 'dotfiles update'
  done
  chmod 755 "$HOME/.config/dotfiles"
fi

# An env.local that's a link to a file that isn't there yet is created through the link, and
# one that can't be, since its folder isn't there either, doesn't stop the install.
newHome dangling <<< '#!/usr/bin/env sh'
ln -s "$HOME/private.env" "$envLocal"
runInstall
test -L "$envLocal"
test -n "$(find "$HOME/private.env" -perm 600)"
grep -qx '# export GOPROXY=' "$HOME/private.env"
test ! -s "$HOME/err"
newHome dangling-folder <<< '#!/usr/bin/env sh'
ln -s "$HOME/gone/private.env" "$envLocal"
runInstall
test ! -e "$envLocal"
test ! -e "$marker"
test ! -s "$HOME/out"
test "$(wc -l < "$HOME/err")" -eq 2
grep -q "^warning: couldn't create $envLocal," "$HOME/err"
givesCommands 'dotfiles update'
# Nor does a folder that can't be made, or a warning that can't be kept.
newHome no-folder <<< '#!/usr/bin/env sh'
rmdir "$HOME/.config/dotfiles"
touch "$HOME/.config/dotfiles"
runInstall
test "$(wc -l < "$HOME/err")" -eq 2
grep -q "^warning: couldn't create $envLocal," "$HOME/err"
DOTFILES_WARNINGS="$HOME/none/warnings" sourceInstall
grep -q "^warning: couldn't create $envLocal," "$HOME/trace"
fails grep -q none/warnings: "$HOME/trace"

# If a later step fails, each script still ends with the warning, and with the step's status.
# bootstrap.sh would install Homebrew on a Mac without it.
cp -R "$tempDir/plain" "$tempDir/failing"
useRepo failing
git -C "$repo" checkout -q -b test
cp "$checkout"/{install,update,bootstrap}.sh "$repo/"
echo 'installSystemPackage() { :; }' >> "$repo/lib/system-packages.sh"
mkdir "$repo/brew"
printf '%s\n' '#!/bin/sh' 'echo "a step failed"' 'exit 3' > "$repo/brew/install.sh"
chmod +x "$repo/brew/install.sh"
unset DOTFILES_WARNINGS
for script in install update bootstrap; do
  if [[ "$script" == bootstrap && "$(uname -s)" == Darwin ]] && ! command -v brew > /dev/null; then continue; fi
  newHome "failing-$script" "$oldEnvLocal" <<< "$loadEnv"
  status=0
  DOTFILES_DIR="$repo" "$repo/$script.sh" < /dev/null > "$HOME/out" 2>&1 || status=$?
  test "$status" = 3
  sed '1,/^a step failed$/d' "$HOME/out" > "$HOME/after"
  test "$(grep -c '^warning: env/env.sh no longer sets GOPROXY and GONOSUMDB,' "$HOME/after")" = 1
done

finishPowerShell

echo "env/install.sh: all checks passed"
