#!/usr/bin/env bash

# Tests env/install.sh in a throwaway home: env.local, the move of earlier versions' settings
# out of ~/.profile, and keeping, once, the Go settings that env/env.sh used to set. The
# values are made up, in the shape those versions wrote.

set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
tempDir=$(mktemp -d)
tempDir=$(cd "$tempDir" && pwd -P)
trap 'rm -rf "$tempDir"' EXIT
unset GOPROXY GONOSUMDB CODESPACES XDG_CONFIG_HOME
export OMARCHY_PATH="$tempDir/no-omarchy"
loadEnv="if [ -r '$repo/env/env.sh' ]; then . '$repo/env/env.sh'; fi"
goProxy='https://goproxy.example.test/mod,https://proxy.golang.org/,direct'
goNoSumDb='github.com/example/*'
oldEnvLocal='# An env.local from before env/env.sh dropped the Go settings'

# Starts a new home with the given ~/.profile, and optionally an env.local.
newHome() {
  export HOME="$tempDir/$1"
  mkdir -p "$HOME/.config/dotfiles"
  cat > "$HOME/.profile"
  envLocal="$HOME/.config/dotfiles/env.local"
  if [[ -n "${2:-}" ]]; then printf '%s\n' "$2" > "$envLocal"; fi
}
# Runs env/install.sh as install.sh does.
runInstall() {
  (export DOTFILESPATH="$repo"; set -e; source "$repo/lib/system-packages.sh"; source "$repo/env/install.sh") > "$HOME/out" 2> "$HOME/err"
}
# What a new login shell gets for a variable.
loginValue() { env -i HOME="$HOME" PATH=/usr/bin:/bin sh -c ". ~/.profile; printf '%s' \"\${$1-}\""; }
# Runs env/install.sh again, and checks that it changes nothing and says nothing.
checkRerun() {
  cp "$HOME/.profile" "$HOME/profile.before"
  cp "$envLocal" "$HOME/env.local.before"
  runInstall
  cmp "$HOME/.profile" "$HOME/profile.before"
  cmp "$envLocal" "$HOME/env.local.before"
  test ! -s "$HOME/out"
  test ! -s "$HOME/err"
}
isPrivate() { test -n "$(find "$envLocal" -perm 600)"; }

# A new machine: env.local lists the names, is readable only by you, and sets nothing, without
# a note about earlier versions.
newHome new <<< '#!/usr/bin/env sh'
rm -f "$envLocal"
runInstall
grep -qxF "$loadEnv" "$HOME/.profile"
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
isPrivate
test ! -s "$HOME/err"
test -z "$(loginValue GOPROXY)"
checkRerun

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
runInstall
grep -qxF "export GOPROXY=$goProxy" "$envLocal"
grep -qxF "export GONOSUMDB=$goNoSumDb" "$envLocal"
grep -qx "Moved GOPROXY from ~/.profile to $envLocal" "$HOME/out"
grep -q 'note: AzureSubscriptionId is no longer set' "$HOME/err"
if grep -q 'note: env/env.sh' "$HOME/err"; then exit 1; fi
cat > "$HOME/expected" <<EOF
export KEEP_ME=1
export GOPROXY=https://own.example.test  # mine
export GOPRIVATE=example.test/private
$loadEnv
export GONOSUMDB=$goNoSumDb
EOF
cmp "$HOME/.profile" "$HOME/expected"
test "$(loginValue GOPROXY)" = "$goProxy"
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
isPrivate
if grep -q '^export GO' "$HOME/.profile"; then exit 1; fi
test -z "$(loginValue GOPROXY)"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"

# Removing an earlier version's line mustn't leave an if with nothing in it: ~/.profile stays.
newHome block <<EOF
if [ -n "\${WORK:-}" ]; then
export GOPROXY=$goProxy
fi
$loadEnv
EOF
cp "$HOME/.profile" "$HOME/profile.before"
runInstall
cmp "$HOME/.profile" "$HOME/profile.before"
grep -q "note: ~/.profile has settings that earlier versions added" "$HOME/err"
if grep -q '^export GOPROXY' "$envLocal"; then exit 1; fi

# A machine that got the settings from env/env.sh keeps them, once, from the shell that runs
# the installer. A line you comment out stays that way, even if the shell still has the value.
newHome migrated "$oldEnvLocal" <<< "$loadEnv"
chmod 644 "$envLocal"
export GOPROXY=$goProxy GONOSUMDB=$goNoSumDb
runInstall
grep -qxF "export GOPROXY='$goProxy'" "$envLocal"
grep -qxF "export GONOSUMDB='$goNoSumDb'" "$envLocal"
grep -qx "Saved GOPROXY from this shell to $envLocal, since env/env.sh no longer sets it. .*" "$HOME/out"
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

# A machine whose shell doesn't have them, such as one that pulled this repo without running the
# installer, gets the names commented out and a note, once. So do values of another shape, and
# codespaces, which point to Codespaces secrets.
newHome lost "$oldEnvLocal" <<< "$loadEnv"
runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
grep -qx "note: env/env.sh no longer sets GOPROXY GONOSUMDB, which earlier versions set on every machine. If this machine needs them, set them in $envLocal" "$HOME/err"
checkRerun
newHome other "$oldEnvLocal" <<< "$loadEnv"
GOPROXY=direct GONOSUMDB='*' runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -q 'note: env/env.sh no longer sets' "$HOME/err"
newHome codespace "$oldEnvLocal" <<< "$loadEnv"
CODESPACES=true GOPROXY=$goProxy GONOSUMDB=$goNoSumDb runInstall
grep -qx '# export GOPROXY=' "$envLocal"
grep -q 'If this machine needs them, set them in Codespaces secrets$' "$HOME/err"

echo "env/install.sh: all checks passed"
