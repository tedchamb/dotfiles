#!/usr/bin/env bash

set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd -P)
tempDir=$(mktemp -d)
tempDir=$(cd "$tempDir" && pwd -P)
trap 'rm -rf "$tempDir"' EXIT
export HOME="$tempDir/test home"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
mkdir -p "$HOME/bin"
export PATH="$HOME/bin:$PATH"
export TEST_OS=Darwin TM_LOG="$HOME/tmutil.log"

cat > "$HOME/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo "$TEST_OS"
EOF
cat > "$HOME/bin/tmutil" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$TM_LOG"
if [[ "${TEST_TM_FAIL:-}" == 1 ]]; then exit 1; fi
if [[ "$1" == isexcluded ]]; then
  printf '[%s] %s\n' "${TEST_TM_STATUS:-Excluded}" "$2"
fi
EOF
chmod +x "$HOME/bin/uname" "$HOME/bin/tmutil"

# Setup is repeatable, quotes the path, and verifies the exclusion.
for _ in 1 2; do
  bash "$repo/ai/worktrees.sh" > "$HOME/setup.out"
  test -d "$HOME/.ai-worktrees"
  grep -q '^Time Machine excludes ' "$HOME/setup.out"
  grep -q 'Spotlight setup' "$HOME/setup.out"
done
test "$(grep -cxF "$HOME/.ai-worktrees" "$TM_LOG")" = 4
TEST_TM_FAIL=1 bash "$repo/ai/worktrees.sh" > "$HOME/setup.out" 2> "$HOME/setup.err"
grep -q "warning: couldn't exclude" "$HOME/setup.err"
if grep -q '^Time Machine excludes ' "$HOME/setup.out"; then exit 1; fi
TEST_TM_STATUS=Included bash "$repo/ai/worktrees.sh" > "$HOME/setup.out" 2> "$HOME/setup.err"
grep -q "warning: couldn't exclude" "$HOME/setup.err"

# Non-macOS setup does nothing.
export TEST_OS=Linux
export HOME="$tempDir/linux home"
test ! -e "$HOME"
bash "$repo/ai/worktrees.sh" > "$tempDir/linux.out"
test ! -e "$HOME"
test ! -s "$tempDir/linux.out"
export HOME="$tempDir/test home"

g() { git -c user.name=CI -c user.email=ci@example.invalid -c commit.gpgsign=false "$@"; }
g init -q -b main "$HOME/seed"
echo one > "$HOME/seed/file"
printf '%s\n' .env .claude/worktrees/ > "$HOME/seed/.gitignore"
echo .env > "$HOME/seed/.worktreeinclude"
g -C "$HOME/seed" add file .gitignore .worktreeinclude
g -C "$HOME/seed" commit -q -m one
git clone -q --bare "$HOME/seed" "$HOME/origin.git"
for parent in one two; do
  git clone -q "$HOME/origin.git" "$HOME/$parent/project"
  git -C "$HOME/$parent/project" config wt.branchPrefix ci/
  echo local-value > "$HOME/$parent/project/.env"
done

first=$(cd "$HOME/one/project" && pwd -P)
second=$(cd "$HOME/two/project" && pwd -P)
export TEST_OS=Darwin
firstPath=$(cd "$first" && bash "$repo/git/wt" feature)
secondPath=$(cd "$second" && bash "$repo/git/wt" feature)
[[ "$firstPath" == "$HOME/.ai-worktrees/project-"*/feature ]]
[[ "$secondPath" == "$HOME/.ai-worktrees/project-"*/feature ]]
test "$firstPath" != "$secondPath"
test "$(git -C "$firstPath" symbolic-ref --short HEAD)" = ci/feature
test "$(cat "$firstPath/.env")" = local-value
test -z "$(git -C "$first" status --porcelain)"
# Starting from another worktree still reuses the same location.
test "$(cd "$firstPath" && bash "$repo/git/wt" feature)" = "$firstPath"

# Existing worktrees, including the old macOS location, stay where they are.
legacy="$first/.claude/worktrees/legacy"
git -C "$first" worktree add -q -b ci/legacy "$legacy"
test "$(cd "$first" && bash "$repo/git/wt" legacy)" = "$legacy"

# Named cleanup finds the external worktree after a squash merge.
echo two > "$firstPath/file"
g -C "$firstPath" commit -q -am two
g -C "$firstPath" push -q origin ci/feature
git clone -q "$HOME/origin.git" "$HOME/github"
g -C "$HOME/github" merge -q --squash origin/ci/feature
g -C "$HOME/github" commit -q -m squash
g -C "$HOME/github" push -q origin main
export TEST_HEAD TEST_MERGE
TEST_HEAD=$(git -C "$firstPath" rev-parse HEAD)
TEST_MERGE=$(git -C "$HOME/github" rev-parse HEAD)
cat > "$HOME/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '1\tMERGED\thttps://github.example/pull/1\t%s\tmain\t%s\n' "$TEST_HEAD" "$TEST_MERGE"
EOF
chmod +x "$HOME/bin/gh"
test "$(cd "$first" && bash "$repo/git/wt" 'done' feature)" = "$first"
test ! -e "$firstPath"
test -z "$(git -C "$first" branch --list ci/feature)"
test "$(git -C "$first" rev-parse main)" = "$TEST_MERGE"

# Linux keeps the old location and ignored-file copying.
export TEST_OS=Linux
linuxPath=$(cd "$second" && bash "$repo/git/wt" linux-feature)
test "$linuxPath" = "$second/.claude/worktrees/linux-feature"
test "$(cat "$linuxPath/.env")" = local-value
test -z "$(git -C "$second" status --porcelain)"

# Exercise the real Time Machine command only inside the throwaway home.
if [[ "$(/usr/bin/uname -s)" == Darwin ]]; then
  export TEST_OS=Darwin
  rm "$HOME/bin/tmutil"
  bash "$repo/ai/worktrees.sh" > "$HOME/setup.out"
  grep -q '^Time Machine excludes ' "$HOME/setup.out"
  /usr/bin/tmutil isexcluded "$HOME/.ai-worktrees" | grep '^\[Excluded\]' > /dev/null
fi

echo "Worktree tests passed"
