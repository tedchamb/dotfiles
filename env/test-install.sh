#!/usr/bin/env bash

# Tests env/install.sh in a throwaway home: env.local, the move of earlier versions' settings
# out of ~/.profile, and keeping the Go settings that env/env.sh used to set. The values are
# made up, in the shape those versions wrote.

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

# Starts a new home with the given ~/.profile.
newHome() {
  export HOME="$tempDir/$1"
  mkdir -p "$HOME"
  cat > "$HOME/.profile"
  envLocal="$HOME/.config/dotfiles/env.local"
}
# Runs env/install.sh as install.sh does.
install() {
  (export DOTFILESPATH="$repo"; set -e; source "$repo/lib/system-packages.sh"; source "$repo/env/install.sh") > "$HOME/out"
}
# What a new login shell gets for a variable.
loginValue() { env -i HOME="$HOME" PATH=/usr/bin:/bin sh -c ". ~/.profile; printf '%s' \"\${$1-}\""; }
# Runs env/install.sh again, and checks that it changes nothing.
checkRerun() {
  cp "$HOME/.profile" "$HOME/profile.before"
  cp "$envLocal" "$HOME/env.local.before"
  install
  cmp "$HOME/.profile" "$HOME/profile.before"
  cmp "$envLocal" "$HOME/env.local.before"
}

# A new machine: env.local lists the names, is readable only by you, and sets nothing.
newHome new <<< '#!/usr/bin/env sh'
install
grep -qxF "$loadEnv" "$HOME/.profile"
grep -qx '# export GOPROXY=' "$envLocal"
grep -qx '# export GONOSUMDB=' "$envLocal"
test -n "$(find "$envLocal" -perm 600)"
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
install 2> "$HOME/err"
grep -qxF "export GOPROXY=$goProxy" "$envLocal"
grep -qxF "export GONOSUMDB=$goNoSumDb" "$envLocal"
grep -qx "Moved GOPROXY from ~/.profile to $envLocal" "$HOME/out"
grep -q 'note: AzureSubscriptionId is no longer set' "$HOME/err"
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

# If env.local sets a name already, its value still wins, and the old line goes in commented
# out. An env.local without a newline at its end gets one.
newHome preset <<EOF
export GOPROXY=$goProxy
export GONOSUMDB=$goNoSumDb
EOF
mkdir -p "$HOME/.config/dotfiles"
printf 'export GOPROXY=' > "$envLocal"
install
test "$(grep -c '^export GOPROXY=' "$envLocal")" = 1
grep -qxF "# export GOPROXY=$goProxy" "$envLocal"
grep -qxF "export GONOSUMDB=$goNoSumDb" "$envLocal"
if grep -q '^export GO' "$HOME/.profile"; then exit 1; fi
test -z "$(loginValue GOPROXY)"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"

# A machine that got the settings from env/env.sh keeps them, from the shell that runs the
# installer. Values of another shape, and codespaces, are left alone.
newHome migrated <<< "$loadEnv"
GOPROXY=$goProxy GONOSUMDB=$goNoSumDb install
grep -qx "Moved GOPROXY from this shell's environment to $envLocal" "$HOME/out"
test "$(loginValue GOPROXY)" = "$goProxy"
test "$(loginValue GONOSUMDB)" = "$goNoSumDb"
GOPROXY=$goProxy GONOSUMDB=$goNoSumDb checkRerun
newHome other <<< "$loadEnv"
GOPROXY=direct GONOSUMDB='*' install
newHome codespace <<< "$loadEnv"
CODESPACES=true GOPROXY=$goProxy GONOSUMDB=$goNoSumDb install
for home in other codespace; do
  if grep -q '^export GO' "$tempDir/$home/.config/dotfiles/env.local"; then exit 1; fi
done

echo "env/install.sh: all checks passed"
