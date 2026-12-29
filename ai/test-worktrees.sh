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

# Only the winner may create or remove the destination.
copyOut() { perl "$repo/skills/clean-up-merged-pr/copy-out.pl" "$HOME/review" "$@"; }
mkdir "$HOME/review"
printf 'binary\0data\r\n' > "$HOME/review/artifact"
copyOut artifact "$HOME/result" > "$HOME/first.log" 2>&1 &
firstCopy=$!
copyOut artifact "$HOME/result" > "$HOME/second.log" 2>&1 &
secondCopy=$!
success=0
if wait "$firstCopy"; then success=$((success + 1)); fi
if wait "$secondCopy"; then success=$((success + 1)); fi
test "$success" = 1
cmp "$HOME/review/artifact" "$HOME/result"
echo keep > "$HOME/taken"
if copyOut artifact "$HOME/taken" 2> /dev/null; then exit 1; fi
grep -qx keep "$HOME/taken"
ln -s artifact "$HOME/review/link"
if copyOut link "$HOME/from-link" 2> /dev/null; then exit 1; fi
if (trap '' XFSZ; ulimit -f 0; copyOut artifact "$HOME/partial") 2> /dev/null; then exit 1; fi
test ! -e "$HOME/partial"
ln -s "$HOME/review" "$HOME/alias"
if copyOut artifact "$HOME/alias/lost" 2> /dev/null; then exit 1; fi
if copyOut ../result "$HOME/escape" 2> /dev/null; then exit 1; fi
ln "$HOME/review/artifact" "$HOME/other-name"
if copyOut artifact "$HOME/linked" 2> /dev/null; then exit 1; fi
test ! -e "$HOME/review/lost"

cat > "$HOME/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo "$TEST_OS"
EOF
cat > "$HOME/bin/tmutil" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$TM_LOG"
if [[ "${TEST_TM_FAIL:-}" == 1 ]]; then exit 1; fi
if [[ "$1" == isexcluded ]]; then
  status=Included
  if [[ -f "$HOME/backup-rule" ]]; then status=Excluded; fi
  printf '[%s] %s\n' "${TEST_TM_STATUS:-$status}" "$2"
elif [[ "$1" == addexclusion && "$2" == "$HOME/.ai-worktrees" ]]; then
  touch "$HOME/backup-rule"
fi
EOF
chmod +x "$HOME/bin/uname" "$HOME/bin/tmutil"

# Setup is repeatable, quotes the path, and verifies the exclusion.
for _ in 1 2; do
  bash "$repo/ai/worktrees.sh" > "$HOME/setup.out"
  test -d "$HOME/.ai-worktrees"
  test -f "$HOME/backup-rule"
done
test "$(grep -cxF addexclusion "$TM_LOG")" = 1
TEST_TM_FAIL=1 bash "$repo/ai/worktrees.sh" > "$HOME/setup.out" 2> "$HOME/setup.err"
grep -q "warning: couldn't exclude" "$HOME/setup.err"
if grep -q '^Time Machine excludes ' "$HOME/setup.out"; then exit 1; fi
TEST_TM_STATUS=Included bash "$repo/ai/worktrees.sh" > "$HOME/setup.out" 2> "$HOME/setup.err"
grep -q "warning: couldn't exclude" "$HOME/setup.err"

# The two Settings lists are independent of the folder-level backup rule.
checkout="$HOME/test checkout"
mkdir -p "$checkout/ai"
cp "$repo/admin.sh" "$repo/install.sh" "$repo/update.sh" "$checkout/"
cp "$repo/ai/worktrees.sh" "$checkout/ai/"
checkExclusions() { bash "$checkout/ai/worktrees.sh" --check; }
echo /usr/local/bin/zsh > "$HOME/login-shell"
cat > "$HOME/bin/dscl" <<'EOF'
#!/bin/sh
test "$*" = ". -read /Users/$(id -un) UserShell" || exit 1
printf 'UserShell: %s\n' "$(cat "$HOME/login-shell")"
EOF
cat > "$HOME/bin/defaults" <<'EOF'
#!/bin/sh
test "$*" = 'read /Library/Preferences/com.apple.TimeMachine SkipPaths' || exit 1
cat "$HOME/options.json"
EOF
cat > "$HOME/bin/df" <<'EOF'
#!/bin/sh
printf 'Mounted on\n/dev/mock 100 50 50 50%% %s\n' "$HOME/Test Volume"
EOF
cat > "$HOME/bin/plutil" <<'EOF'
#!/bin/sh
if [ "$1" = -convert ]; then cat; exit; fi
if [ "${TEST_PROTECTED:-}" = 1 ]; then exit 1; fi
cat "$HOME/privacy.json"
EOF
cat > "$HOME/bin/sudo" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$HOME/admin.log"
if [[ "${TEST_ADMIN_DENIED:-}" == 1 ]]; then exit 1; fi
if [[ $# == 4 && "$*" == "/usr/bin/chsh -s /bin/zsh $(id -un)" ]]; then
  if [[ "${TEST_SKIP_SHELL_CHANGE:-}" != 1 ]]; then echo /bin/zsh > "$HOME/login-shell"; fi
elif [[ $# == 4 && "$*" == "/usr/bin/tmutil addexclusion -p $HOME/.ai-worktrees" ]]; then
  printf '["%s"]\n' "$HOME/.ai-worktrees" > "$HOME/options.json"
elif [[ "$*" == "/usr/bin/plutil -extract Exclusions json -o - $HOME/Test Volume/.Spotlight-V100/VolumeConfiguration.plist" ]]; then
  cat "$HOME/privacy.json"
else
  exit 1
fi
EOF
cat > "$HOME/bin/open" <<'EOF'
#!/bin/sh
echo "$*" >> "$HOME/open.log"
if [ "${TEST_CHOOSE_FOLDER:-}" = 1 ]; then
  printf '["/System/Volumes/Data%s/"]\n' "$HOME/.ai-worktrees" > "$HOME/privacy.json"
fi
EOF
chmod +x "$HOME/bin/"{dscl,defaults,df,plutil,sudo,open}

printf '["%s-old"]\n' "$HOME/.ai-worktrees" > "$HOME/options.json"
echo '[]' > "$HOME/privacy.json"
if checkExclusions > "$HOME/check.out" 2>&1; then exit 1; fi
grep -Fq 'Time Machine > Options: missing' "$HOME/check.out"
grep -Fq 'Spotlight > Search Privacy: missing' "$HOME/check.out"
grep -Fq 'dotfiles update --admin' "$HOME/check.out"
test ! -e "$HOME/admin.log"
test ! -e "$HOME/open.log"

# If Time Machine blocks the change, give manual steps for both lists without
# opening Settings or prompting for the unchecked Spotlight list.
if TEST_ADMIN_DENIED=1 "$checkout/update.sh" --admin < /dev/null > "$HOME/setup.out" 2>&1; then exit 1; fi
grep -Fq "couldn't add the fixed path" "$HOME/setup.out"
grep -Fq 'System Settings > General > Time Machine > Options' "$HOME/setup.out"
grep -Fq 'System Settings > Spotlight > Search Privacy' "$HOME/setup.out"
grep -Fq 'Command+Shift+G' "$HOME/setup.out"
grep -Fq "$HOME/.ai-worktrees" "$HOME/setup.out"
grep -Fq 'System Settings > Privacy & Security > Full Disk Access' "$HOME/setup.out"
test "$(wc -l < "$HOME/admin.log")" -eq 1
test ! -e "$HOME/open.log"
rm "$HOME/admin.log"

# --admin doesn't need a git remote, reinstall or doctor. Opening the privacy
# pane isn't success: check the choice after Return and don't add entries twice.
if "$checkout/install.sh" --admin <<< '' > "$HOME/setup.out" 2>&1; then exit 1; fi
grep -Fq 'Time Machine > Options: listed' "$HOME/setup.out"
grep -Fq 'Spotlight > Search Privacy: missing' "$HOME/setup.out"
TEST_CHOOSE_FOLDER=1 "$checkout/update.sh" --admin <<< '' > "$HOME/setup.out"
checkExclusions
"$checkout/update.sh" --admin < /dev/null
test ! -e "$HOME/.profile"
test "$(cat "$HOME/login-shell")" = /usr/local/bin/zsh
test "$(grep -c 'tmutil addexclusion' "$HOME/admin.log")" = 1
test "$(wc -l < "$HOME/open.log")" -eq 2

# A protected list isn't a pass or a claim that the folder is missing.
rm "$HOME/admin.log" "$HOME/open.log"
if TEST_PROTECTED=1 checkExclusions > "$HOME/check.out" 2>&1; then exit 1; fi
grep -Fq 'Spotlight > Search Privacy: unverified' "$HOME/check.out"
test ! -e "$HOME/admin.log"
test ! -e "$HOME/open.log"
if TEST_TM_STATUS=Included checkExclusions > "$HOME/check.out" 2>&1; then exit 1; fi
grep -Fq "Time Machine didn't confirm" "$HOME/check.out"

# If only Spotlight is inaccessible, don't ask for a Time Machine entry again.
if TEST_ADMIN_DENIED=1 "$checkout/admin.sh" <<< '' > "$HOME/setup.out" 2>&1; then exit 1; fi
grep -Fq 'Spotlight > Search Privacy: unverified' "$HOME/setup.out"
grep -Fq 'System Settings > Spotlight > Search Privacy' "$HOME/setup.out"
if grep -Fq 'System Settings > General > Time Machine > Options' "$HOME/setup.out"; then exit 1; fi
test "$(wc -l < "$HOME/admin.log")" -eq 1
test ! -e "$HOME/open.log"
rm "$HOME/admin.log"

# Run the real zsh setup with local plugin folders and no unrelated installers.
git -C "$checkout" init -q -b test
export ZSH_CUSTOM="$HOME/.oh-my-zsh/custom"
mkdir -p "$ZSH_CUSTOM/plugins/"{zsh-autosuggestions,zsh-syntax-highlighting} "$checkout/"{zsh,git,p10k}
touch "$HOME/.oh-my-zsh/oh-my-zsh.sh" "$checkout/git/install.zsh" "$checkout/p10k/install.zsh"
cp "$repo/zsh/install.sh" "$checkout/zsh/"
# install.sh and zsh/install.sh install Linux packages through this.
mkdir -p "$checkout/lib"
cp "$repo/lib/system-packages.sh" "$checkout/lib/"
for component in env brew fonts pwsh logfmtpp delta fzf zoxide mise npm ghostty gh ai vscode claude mcp skills; do
  mkdir -p "$checkout/$component"
  printf '#!/bin/sh\n:\n' > "$checkout/$component/install.sh"
  chmod +x "$checkout/$component/install.sh"
done
printf '#!/bin/sh\necho "doctor ran"\n' > "$checkout/doctor.sh"
chmod +x "$checkout/doctor.sh"
echo /bin/bash > "$HOME/login-shell"
SHELL=/bin/bash TEST_PROTECTED=1 "$checkout/install.sh" > "$HOME/install.out" 2>&1
grep -Fq 'dotfiles update --admin' "$HOME/install.out"
grep -Fq 'login shell is /bin/bash' "$HOME/install.out"
if "$checkout/admin.sh" --check > "$HOME/check.out" 2>&1; then exit 1; fi
grep -Fq './admin.sh' "$HOME/check.out"
test ! -e "$HOME/admin.log"

# Don't rely on a stale $SHELL or on chsh returning success.
if TEST_SKIP_SHELL_CHANGE=1 "$checkout/admin.sh" > "$HOME/setup.out" 2>&1; then exit 1; fi
grep -Fq "couldn't confirm the switch" "$HOME/setup.out"
rm "$HOME/admin.log"
SHELL=/bin/zsh "$checkout/admin.sh" < /dev/null
SHELL=/bin/bash "$checkout/admin.sh" < /dev/null
test "$(cat "$HOME/login-shell")" = /bin/zsh
test "$(grep -c '/usr/bin/chsh' "$HOME/admin.log")" = 1

for script in install update; do
  echo /bin/bash > "$HOME/login-shell"
  rm "$HOME/.profile"
  TEST_PROTECTED=1 "$checkout/$script.sh" --full < /dev/null > "$HOME/full.out" 2>&1
  test -f "$HOME/.profile"
  test "$(cat "$HOME/login-shell")" = /bin/zsh
  test "$(grep -c '^System Settings lists ' "$HOME/full.out")" = 1
  if grep -q '!!! WARNING' "$HOME/full.out"; then exit 1; fi
done
grep -qx 'doctor ran' "$HOME/full.out"
test ! -e "$HOME/open.log"

# Non-macOS setup does nothing.
export TEST_OS=Linux
export HOME="$tempDir/linux home"
test ! -e "$HOME"
bash "$repo/ai/worktrees.sh" > "$tempDir/linux.out"
checkExclusions >> "$tempDir/linux.out"
"$checkout/admin.sh" --check >> "$tempDir/linux.out"
"$checkout/admin.sh" > /dev/null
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
(
  git clone -q "$HOME/origin.git" "$HOME/candidates"
  cd "$HOME/candidates"
  candidates() { bash "$repo/skills/clean-up-merged-pr/candidates.sh" refs/remotes/origin/main "$1"; }
  bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > inventory.out
  test ! -s inventory.out
  git branch -q --track unpushed origin/main
  candidates before > listing
  test ! -s listing
  tip=$(git rev-parse HEAD)
  git update-ref refs/remotes/origin/topic "$tip"
  git branch -q --track local origin/topic
  # Release the worktree between the upstream list and the candidate list.
  # Its live upstream wasn't in the first scan, so it cannot be classified.
  git worktree add -q "$HOME/during-scan" local
  mkdir "$HOME/release-during-scan"
  cat > "$HOME/release-during-scan/git" <<'EOF'
#!/usr/bin/env bash
PATH=${PATH#*:}
if [[ $1 == for-each-ref && $2 == --format=*upstream* ]]; then
  git "$@" || exit 1
  git worktree remove "$HOME/during-scan"
  exit
fi
exec git "$@"
EOF
  chmod +x "$HOME/release-during-scan/git"
  PATH="$HOME/release-during-scan:$PATH" candidates after > listing
  test ! -e "$HOME/during-scan"
  test ! -s listing
  touch -t 200101010000 .git/FETCH_HEAD
  candidates before > listing
  grep -qx "$(printf 'live\tlocal\t%s\ttopic' "$tip")" listing
  candidates after > listing
  test ! -s listing
  touch .git/FETCH_HEAD
  candidates before > listing
  test ! -s listing
  git update-ref -d refs/remotes/origin/topic "$tip"
  candidates before > listing
  grep -qx "$(printf 'gone\tlocal\t%s\ttopic' "$tip")" listing
  candidates after > listing
  grep -qx "$(printf 'gone\tlocal\t%s\ttopic' "$tip")" listing
  git config branch.local.cleanUpChecked "$tip"
  for pass in before after; do
    candidates "$pass" > listing
    test ! -s listing
  done
  # The fork was reset while the base repository stayed at its current tip.
  git remote add upstream "$HOME/seed"
  stale=$(echo 'fork only' | g commit-tree 'HEAD^{tree}' -p HEAD)
  git update-ref refs/remotes/origin/main "$stale"
  export GIT_CONFIG_GLOBAL="$HOME/fixture.gitconfig"
  git config --global branch.local.cleanUpChecked "$stale"
  candidates after > listing
  test ! -s listing
  bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > inventory.out
  grep -Fq '1 marked branch,' inventory.out
  git fetch -q upstream '+refs/heads/main:refs/remotes/upstream/main'
  test "$(git rev-parse origin/main)" = "$stale"
  git fetch -q --prune origin '+refs/heads/*:refs/remotes/origin/*'
  test "$(git rev-list "$stale" --not origin/main upstream/main)" = "$stale"
  git branch integrated "$tip"
  git update-ref refs/remotes/origin/main "$stale"
  candidates after > listing
  grep -qx "$(printf 'merged\tintegrated\t%s' "$tip")" listing
  git worktree add -q "$HOME/busy" integrated
  git worktree add -q --detach "$HOME/review checkout" "$tip"
  for i in {1..12}; do git branch "merged-$i" "$tip"; done
  candidates after > listing
  test "$(grep -c '^merged' listing)" = 10
  if grep -q integrated listing; then exit 1; fi
  snapshot() {
    git for-each-ref --format='%(refname) %(objectname)'
    git config --local --get-regexp cleanupchecked
    git worktree list --porcelain
  }
  snapshot > before-inventory
  bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > inventory.out
  snapshot > after-inventory
  cmp before-inventory after-inventory
  grep -Fq '1 marked branch, 2 worktree registrations (1 detached)' inventory.out
  mkdir "$HOME/legacy-git"
  cat > "$HOME/legacy-git/git" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == worktree && $2 == list ]]; then
  if [[ -n ${MODERN_BAD:-} ]]; then
    if [[ $3 == -h ]]; then echo 'usage: git worktree list [--porcelain [-z]]'; exit 129; fi
    if [[ $MODERN_BAD == truncated ]]; then
      printf 'worktree %s\0HEAD %040d\0branch refs/heads/main\0\0worktree /partial' "$PWD" 0
    elif [[ $MODERN_BAD == omitted ]]; then
      printf 'worktree %s\0HEAD %040d\0branch refs/heads/main\0\0' "$PWD" 0
    fi
    exit 0
  fi
  if [[ $3 == -h ]]; then echo 'usage: git worktree list [--porcelain]'; exit 129; fi
  if [[ $4 == -z ]]; then exit 129; fi
  if [[ ${LEGACY_BAD:-} == 1 ]]; then
    printf 'worktree /main\nHEAD %040d\nbranch refs/heads/main\n\nworktree /path\n\nHEAD %040d\nbranch refs/heads/topic\n\n' 0 0
    exit
  fi
  if [[ ${LEGACY_BAD:-} == 2 ]]; then
    PATH=${PATH#*:}
    git worktree list --porcelain
    printf 'worktree %s\nHEAD %040d\nbranch refs/heads/topic\n\n' "$HOME/busy" 0
    exit
  fi
  if [[ ${LEGACY_BAD:-} == 3 ]]; then
    PATH=${PATH#*:}
    git worktree list --porcelain | sed 's|/busy$|/different|'
    exit
  fi
fi
PATH=${PATH#*:}
exec git "$@"
EOF
  chmod +x "$HOME/legacy-git/git"
  PATH="$HOME/legacy-git:$PATH" bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > legacy.out
  cmp inventory.out legacy.out
  for bad in empty truncated omitted; do
    if PATH="$HOME/legacy-git:$PATH" MODERN_BAD=$bad bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > partial 2> mismatch; then
      exit 1
    fi
    test ! -s partial
    grep -q 'counts unknown' mismatch
  done
  if PATH="$HOME/legacy-git:$PATH" LEGACY_BAD=1 bash "$repo/skills/clean-up-merged-pr/inventory.sh" paths > /dev/null 2>&1; then exit 1; fi
  if PATH="$HOME/legacy-git:$PATH" LEGACY_BAD=2 bash "$repo/skills/clean-up-merged-pr/inventory.sh" paths "$HOME/busy" > /dev/null 2>&1; then exit 1; fi
  if PATH="$HOME/legacy-git:$PATH" LEGACY_BAD=3 bash "$repo/skills/clean-up-merged-pr/inventory.sh" paths > /dev/null 2> mismatch; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -q 'Ambiguous worktree listing' mismatch
  if PATH="$HOME/legacy-git:$PATH" LEGACY_BAD=3 bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > partial 2> mismatch; then exit 1; fi
  test ! -s partial
  grep -q 'counts unknown' mismatch
  git worktree add -q --detach "$HOME/unborn"
  git -C "$HOME/unborn" symbolic-ref HEAD refs/heads/unborn-topic
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$tip" refs/remotes/origin/main unborn-topic > /dev/null 2> unborn.err; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -Fq 'unborn branch' unborn.err
  git config branch.unborn-topic.remote origin
  git config branch.unborn-topic.merge refs/pull/42/head
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$tip" refs/remotes/origin/main other \
      --pr 42 origin - > /dev/null 2> unborn.err; then exit 1; else test "$?" = 2; fi
  grep -Fq 'unborn branch' unborn.err
  git update-ref refs/heads/local "$stale"
  bash "$repo/skills/clean-up-merged-pr/inventory.sh" summary > inventory.out
  grep -Fq '0 marked branches' inventory.out
  long=$(printf '%190s' x | tr ' ' x)
  echo a > "$long"
  echo b > '   '
  echo c > ' leading'
  echo d > 'trailing '
  git add -- "$long" '   ' ' leading' 'trailing '
  g commit -qm 'path preview'
  git rev-parse HEAD | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  grep -Fq '[shortened]' details
  grep -Fq '"   "' details
  grep -Fxq '  - " leading"' details
  grep -Fxq '  - "trailing "' details
  merge=$(echo 'preview merge' | g commit-tree 'HEAD^{tree}' -p "$stale" -p HEAD)
  echo "$merge" | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  test "$(grep -cFx "$merge" details)" = 1
  grep -Fq '[shortened]' details
  git diff --ignore-submodules=none --no-renames --name-only -z "$merge^1" "$merge" -- | tr '\0' '\n' > full-paths
  grep -Fxq "$long" full-paths
  unchanged=$(echo 'unchanged merge' | g commit-tree 'HEAD^{tree}' -p HEAD -p "$stale")
  echo "$unchanged" | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  grep -Fq '(no changed paths)' details
  if grep -q 'shortened' details; then exit 1; fi
  git update-index --add --cacheinfo "160000,$tip,module"
  gitlink=$(echo gitlink | g commit-tree "$(git write-tree)" -p HEAD -p "$stale")
  git config diff.ignoreSubmodules all
  echo "$gitlink" | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  grep -Fxq '  - module' details
  git diff --ignore-submodules=none --no-renames --name-only -z "$gitlink^1" "$gitlink" -- | tr '\0' '\n' > full-paths
  grep -Fxq module full-paths
  for i in {1..10}; do echo "$i" > "path-$i"; done
  git add -- path-*
  echo 'many files' | g commit-tree "$(git write-tree)" -p HEAD |
    bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  grep -Fxq '  ... 3 more paths' details
  for i in {1..129}; do
    printf 'commit refs/heads/batch\ncommitter CI <ci@example.invalid> now\ndata <<END\nbatch %d\nEND\n\n' "$i"
  done | git fast-import --quiet --date-format=now
  git rev-list batch | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > details
  test "$(grep -c '^  batch ' details)" = 129
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$tip" refs/remotes/origin/main batch > preview; then
    exit 1
  else
    test "$?" = 1
  fi
  test "$(grep -c '^  batch ' preview)" = 10
  grep -Fxq '129 not in PR or default' preview
)
for parent in one two; do
  git clone -q "$HOME/origin.git" "$HOME/$parent/project"
  git -C "$HOME/$parent/project" config wt.branchPrefix ci/
  echo local-value > "$HOME/$parent/project/.env"
done

first=$(cd "$HOME/one/project" && pwd -P)
second=$(cd "$HOME/two/project" && pwd -P)
(
  cd "$first"
  head=$(git rev-parse HEAD)
  git branch 01 "$head"
  extra=$(echo 'local only' | g commit-tree 'HEAD^{tree}' -p HEAD)
  git branch 1 "$extra"
  checkBranches() { bash "$repo/skills/clean-up-merged-pr/check-branches.sh" "$1" "$head" refs/remotes/origin/main "${@:2}"; }
  checkBranches 01
  if checkBranches 1 > "$HOME/branch.log"; then exit 1; else test "$?" = 1; fi
  grep -q 'local only' "$HOME/branch.log"
  if checkBranches 01 1 > "$HOME/branch.log"; then exit 1; else test "$?" = 1; fi
  git config branch.1.remote origin
  git config branch.1.merge refs/heads/alias
  if checkBranches alias > "$HOME/branch.log"; then exit 1; else test "$?" = 1; fi
  grep -qx 'Branch 1:' "$HOME/branch.log"
  git update-ref refs/remotes/origin/main "$extra"
  checkBranches 1
  git update-ref refs/remotes/origin/main "$head"
  head=0000000000000000000000000000000000000000
  if checkBranches 01 2> /dev/null; then exit 1; else test "$?" = 2; fi
)
(
  git clone -q "$HOME/origin.git" "$HOME/fork-test"
  cd "$HOME/fork-test"
  head=$(git rev-parse HEAD)
  extra=$(echo 'fork fix' | g commit-tree 'HEAD^{tree}' -p HEAD)
  git remote add contributor https://github.com/user/project.git
  git remote set-url --add contributor https://github.com/other/mirror.git
  git config remote.contributor.fetch '+refs/heads/other:refs/remotes/contributor/other'
  for b in alias by-url narrow user/main unrelated; do git branch "$b" "$extra"; done
  git config branch.alias.remote origin
  git config branch.alias.merge refs/pull/12/head
  git config branch.by-url.remote git@github.com:user/project.git
  git config branch.by-url.merge refs/heads/main
  git config --add branch.by-url.merge refs/heads/other
  git config branch.narrow.remote contributor
  git config branch.narrow.merge refs/heads/main
  git config url.https://github.com/other/.insteadOf gh:
  git config url.https://github.com/user/.insteadOf gh:user/
  git remote add short gh:user/project.git
  git branch rewritten "$extra"
  git config branch.rewritten.remote short
  git config branch.rewritten.merge refs/heads/main
  git branch alternate "$extra"
  git config branch.alternate.remote ssh://git@ssh.github.com:443/user/project.git
  git config branch.alternate.merge refs/heads/main
  git branch custom "$extra"
  git config branch.custom.remote git@personal-alias:user/project.git
  git config branch.custom.merge refs/heads/main
  git config branch.unrelated.remote origin
  git config branch.unrelated.merge refs/heads/main
  git branch other-pr "$extra"
  git config branch.other-pr.remote contributor
  git config branch.other-pr.merge refs/pull/12/head
  forkCheck() {
    bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main main --pr 12 origin github.com/user/project "$@"
  }
  if forkCheck > "$HOME/fork.log" 2>&1; then exit 1; else test "$?" = 1; fi
  test "$(grep -c '^Branch ' "$HOME/fork.log")" = 7
  for b in alias by-url narrow user/main rewritten alternate custom; do grep -Fxq "Branch $b:" "$HOME/fork.log"; done
  if grep -Eq 'github.com|personal-alias' "$HOME/fork.log"; then exit 1; fi
  [[ $(grep -A1 '^Branch alternate:' "$HOME/fork.log") == *"head upstream"* ]]
  git branch topic "$extra"
  git config branch.topic.remote origin
  git config branch.topic.merge refs/heads/main
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main topic \
      --pr 13 origin github.com/user/project > "$HOME/topic.log"; then exit 1; else test "$?" = 1; fi
  grep -Fxq 'Branch topic:' "$HOME/topic.log"
  git branch local-ref "$extra"
  git config branch.local-ref.remote .
  git config branch.local-ref.merge refs/remotes/origin/topic
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main topic \
      --pr 13 origin - > "$HOME/topic.log"; then exit 1; else test "$?" = 1; fi
  grep -Fxq 'Branch local-ref:' "$HOME/topic.log"
  git branch leading-slash "$extra"
  git config branch.leading-slash.remote git@github.com:/user/project.git
  git config branch.leading-slash.merge refs/heads/topic
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main topic \
      --pr 13 origin github.com/user/project > "$HOME/topic.log"; then exit 1; else test "$?" = 1; fi
  grep -Fxq 'Branch local-ref:' "$HOME/topic.log"
  [[ $(grep -A1 '^Branch leading-slash:' "$HOME/topic.log") == *"head upstream"* ]]
  git branch numeric "$extra"
  git config branch.numeric.remote git@github.com:123/project.git
  git config branch.numeric.merge refs/heads/other
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main other \
      --pr 14 origin github.com/123/project > "$HOME/topic.log"; then exit 1; else test "$?" = 1; fi
  grep -Fxq 'Branch numeric:' "$HOME/topic.log"
  git worktree add -q "$HOME/alias copy" alias
  if GIT_TRACE_SETUP="$HOME/omit.trace" forkCheck > /dev/null 2>&1; then exit 1; else test "$?" = 2; fi
  if grep -Fq "$HOME/alias copy" "$HOME/omit.trace"; then exit 1; fi
  if forkCheck "$HOME/alias copy" > "$HOME/fork.log"; then exit 1; else test "$?" = 1; fi
  test "$(grep -c '^Branch alias:' "$HOME/fork.log")" = 1
  # Git permits two registrations for one branch when explicitly requested.
  git worktree add -q --force "$HOME/second alias" alias
  if forkCheck "$HOME/alias copy" > /dev/null 2> "$HOME/duplicates"; then exit 1; else test "$?" = 2; fi
  grep -Fq "$(printf '%q' "$HOME/second alias")" "$HOME/duplicates"
  if forkCheck "$HOME/alias copy" "$HOME/second alias" > "$HOME/fork.log"; then exit 1; else test "$?" = 1; fi
  test "$(grep -c '^Branch alias:' "$HOME/fork.log")" = 1
  git worktree remove "$HOME/second alias"
  git switch -q --detach
  git worktree add -q "$HOME/fork main" main
  git remote rename origin upstream
  git remote add origin https://github.com/user/project.git
  git update-ref refs/remotes/origin/main "$head"
  git config branch.main.remote origin
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main main \
      --pr 12 upstream github.com/user/project "$HOME/alias copy" > /dev/null 2> "$HOME/fork.err"; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -Fq "$(printf '%q' "$HOME/fork main")" "$HOME/fork.err"
  git worktree remove "$HOME/fork main"
  git switch -q main
  g commit --allow-empty -qm 'unpublished fork default'
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main main \
      --pr 12 upstream github.com/user/project "$HOME/alias copy" > "$HOME/fork.log"; then
    exit 1
  else
    test "$?" = 1
  fi
  grep -Fxq 'Branch main:' "$HOME/fork.log"
  git config branch.local-ref.merge refs/remotes/upstream/topic
  git worktree add -q "$HOME/"$'with\ttab' local-ref
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main topic \
      --pr 13 upstream - > /dev/null 2> "$HOME/fork.err"; then exit 1; else test "$?" = 2; fi
  grep -Fq 'local-ref (head upstream)' "$HOME/fork.err"
  git branch named-ref "$extra"
  git config branch.named-ref.remote .
  git config branch.named-ref.merge refs/remotes/contributor/topic
  git worktree add -q "$PWD"$'\n' named-ref
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" before "$head" refs/remotes/origin/main topic \
      --pr 13 upstream github.com/user/project > /dev/null 2> "$HOME/fork.err"; then exit 1; else test "$?" = 2; fi
  if [[ $(git worktree list -h 2>&1) == *-z* ]]; then
    grep -Fq 'named-ref (head upstream)' "$HOME/fork.err"
  else
    grep -Fq 'Ambiguous worktree listing' "$HOME/fork.err"
  fi
)
export TEST_OS=Darwin
# Individually matched paths share one ignore check, including unusual filenames.
printf '%s\n' '*.local' >> "$first/.git/info/exclude"
printf '%s\n' '*.local' other.txt >> "$first/.worktreeinclude"
for n in 1 2 3 4 5 6; do echo "$n" > "$first/file $n.local"; done
echo extra > "$first/"$'two\nlines.local'
echo literal > "$first/:(glob)config.local"
mkdir -p "$first/.claude/worktrees/other"
echo excluded > "$first/.claude/worktrees/other/nested.local"
echo unignored > "$first/other.txt"
firstPath=$(cd "$first" && GIT_TRACE="$HOME/trace" bash "$repo/git/wt" feature 2> "$HOME/copy.log")
test "$(grep -c 'built-in: git check-ignore' "$HOME/trace")" = 1
grep -Fq 'and 4 more' "$HOME/copy.log"
test "$(cat "$firstPath/:(glob)config.local")" = literal
test ! -e "$firstPath/.claude/worktrees"
test "$(cat "$firstPath/file 6.local")" = 6
test "$(cat "$firstPath/"$'two\nlines.local')" = extra
test ! -e "$firstPath/other.txt"
rm "$first/other.txt"
echo .env > "$first/.worktreeinclude"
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

# Check the registration from the main checkout, before running git in the worktree.
checkLink() {
  (cd "$first" && bash "$repo/skills/clean-up-merged-pr/check-worktree.sh" "$1")
}
checkLink "$legacy"
(
  cd "$first"
  head=$(git rev-parse HEAD)
  checks() { bash "$repo/skills/clean-up-merged-pr/checks.sh" "$1" "$head" refs/remotes/origin/main "${@:2}"; }
  checks before ci/legacy "$legacy" > "$HOME/preflight"
  grep -q 'Local branches' "$HOME/preflight"
  checks before ci > "$HOME/preflight"
  if checks before ci/legacy 2> /dev/null; then exit 1; else test "$?" = 2; fi
  cp "$first/.env" "$legacy/.env"
  checks before ci/legacy "$legacy" > "$HOME/preflight"
  mkdir "$HOME/compare-failure"
  printf '#!/bin/sh\nexit 2\n' > "$HOME/compare-failure/cmp"
  chmod +x "$HOME/compare-failure/cmp"
  if PATH="$HOME/compare-failure:$PATH" checks worktree "$legacy" > "$HOME/preflight" 2>&1; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -q 'cannot compare' "$HOME/preflight"
  if (cd "$legacy" && checks worktree "$legacy") > /dev/null 2>&1; then exit 1; else test "$?" = 2; fi
  git worktree add -q --detach "$HOME/sibling"
  if (cd "$HOME/sibling" && checks worktree "$legacy") > /dev/null 2> "$HOME/sibling.err"; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -Fq 'primary checkout' "$HOME/sibling.err"
  git worktree remove "$HOME/sibling"
  printf 'local\0value\n' > "$legacy/.env"
  if checks worktree "$legacy" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -q '!! .env' "$HOME/preflight"
  rm "$legacy/.env"
  mkdir "$legacy/private" "$HOME/shared"
  ln -s "$HOME/shared" "$first/private"
  echo copy > "$HOME/shared/input"
  cp "$HOME/shared/input" "$legacy/private/input"
  echo private/input >> "$first/.git/info/exclude"
  if checks worktree "$legacy" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -Fq '!! private/input' "$HOME/preflight"
  rm "$first/private" "$legacy/private/input"
  ln -s "$first/.env" "$legacy/.env"
  if checks before ci/legacy "$legacy" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -q '!! .env' "$HOME/preflight"
  rm "$legacy/.env"
  echo edits >> "$legacy/file"
  echo note > "$legacy/.env"
  if checks before ci/legacy "$legacy" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -q '!! .env' "$HOME/preflight"
  grep -q ' M file' "$HOME/preflight"
  if checks worktree "$HOME/unknown" > /dev/null 2>&1; then exit 1; else test "$?" = 2; fi
  git clone -q "$HOME/origin.git" "$HOME/own"
  checks clone "$HOME/own" > "$HOME/preflight"
  git -C "$HOME/own" worktree add -q --detach "$HOME/dependent"
  if checks clone "$HOME/own" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -Fq "$HOME/dependent" "$HOME/preflight"
  git -C "$HOME/own" worktree remove "$HOME/dependent"
  g -C "$HOME/own" commit -q --allow-empty -m unpublished
  if checks clone "$HOME/own" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -Fq "$(git -C "$HOME/own" rev-parse HEAD)" "$HOME/preflight"
  for n in 2 3 4; do g -C "$HOME/own" commit -q --allow-empty -m "extra $n"; done
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" clone - - "$HOME/own" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  grep -q '1 more' "$HOME/preflight"
  if SHOW_ALL_COMMITS=1 checks clone "$HOME/own" > "$HOME/preflight"; then exit 1; else test "$?" = 1; fi
  test "$(grep -Ec '^[0-9a-f]{40}$' "$HOME/preflight")" = 4
  if [[ $(git merge-tree -h 2>&1) == *merge-base* ]]; then
    reworded=$(echo reworded | g commit-tree 'HEAD^{tree}' -p 'HEAD^')
    git branch equivalent "$reworded"
    checks branch equivalent
    # Whitespace changes keep the patch ID but not the resulting tree.
    (
      export GIT_INDEX_FILE="$HOME/different-index"
      git read-tree HEAD
      blob=$(printf 't wo\n' | git hash-object -w --stdin)
      git update-index --cacheinfo "100644,$blob,file"
      near=$(printf 'unpublished spacing\n' | g commit-tree "$(git write-tree)" -p 'HEAD^')
      git branch near "$near"
      if checks branch near > "$HOME/near"; then exit 1; else test "$?" = 1; fi
      grep -Fxq "$near" "$HOME/near"
      grep -Fq 'unpublished spacing' "$HOME/near"
      grep -Fxq '  - file' "$HOME/near"
    )
  fi
  git branch history "$head"
  for n in 1 2 3; do
    commit=$(echo "unpublished $n" | g commit-tree 'HEAD^{tree}' -p HEAD)
    git update-ref refs/heads/history "$commit"
  done
  git update-ref refs/heads/history "$head"
  for mode in first branch; do
    if GIT_TRACE="$HOME/$mode.trace" checks "$mode" history > "$HOME/unique"; then exit 1; else test "$?" = 1; fi
    count=$(grep -Ec '^[0-9a-f]{40}$' "$HOME/unique")
    if [[ $mode == first ]]; then
      grep -q 'Preview limit reached' "$HOME/unique"
    elif grep -q 'Preview limit reached' "$HOME/unique"; then exit 1; fi
    if [[ $mode == first ]]; then test "$count" = 1; else test "$count" = 3; fi
    test "$(grep -c 'rev-parse -q --verify .*\^2' "$HOME/$mode.trace")" = "$count"
  done
  { git reflog show --format=%H refs/heads/history && printf '%s\n' refs/heads/history "^$head" '^refs/remotes/origin/main'; } |
    git rev-list --stdin | bash "$repo/skills/clean-up-merged-pr/commit-details.sh" . > "$HOME/all-history"
  test "$(grep -c 'unpublished [123]' "$HOME/all-history")" = 3
  # A failure after some output must not become a normal finding or a pass.
  mkdir "$HOME/failing"
  cat > "$HOME/failing/git" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == -C && $3 == worktree && ${FAIL_INVENTORY:-} == 1 ]]; then
  echo "worktree $2"
  exit 11
fi
if [[ $1 == rev-list || ( $1 == -C && $3 == rev-list ) ]]; then
  cat > /dev/null
  echo "$TEST_COMMIT"
  exit 11
fi
PATH=${PATH#*:}
exec git "$@"
EOF
  chmod +x "$HOME/failing/git"
  export TEST_COMMIT="$commit"
  if PATH="$HOME/failing:$PATH" FAIL_INVENTORY=1 checks clone "$HOME/own" > /dev/null 2> "$HOME/list.err"; then
    exit 1
  else
    test "$?" = 2
  fi
  grep -q 'Check failed' "$HOME/list.err"
  if PATH="$HOME/failing:$PATH" checks first history > /dev/null 2>&1; then exit 1; else test "$?" = 2; fi
  if PATH="$HOME/failing:$PATH" SHOW_ALL_COMMITS=1 checks clone "$HOME/own" > /dev/null 2>&1; then
    exit 1
  else
    test "$?" = 2
  fi
)
relative="$HOME/relative worktree"
if [[ $(git -C "$first" worktree add -h 2>&1) == *relative-paths* ]]; then
  git -C "$first" worktree add -q --detach --relative-paths "$relative"
  grep -q '^gitdir: \.\./' "$relative/.git"
else
  git -C "$first" worktree add -q --detach "$relative"
fi
checkLink "$relative"
if GIT_DIR="$first/.git" checkLink "$relative" 2> /dev/null; then exit 1; fi
ln -s "$legacy" "$HOME/linked-worktree"
if checkLink "$HOME/linked-worktree" 2> "$HOME/link.err"; then exit 1; fi
grep -Fq "$HOME/linked-worktree: the worktree folder is a symbolic link" "$HOME/link.err"
if checkLink "$HOME/linked-worktree/" 2> /dev/null; then exit 1; fi
if checkLink "$linuxPath" 2> /dev/null; then exit 1; fi
otherAdmin=$(git -C "$first" rev-parse --resolve-git-dir "$relative/.git")
mv "$otherAdmin/commondir" "$otherAdmin/saved"
printf '%s\n' "$second/.git" > "$otherAdmin/commondir"
if checkLink "$relative" 2> "$HOME/link.err"; then exit 1; fi
grep -Fq "the common directory doesn't match" "$HOME/link.err"
mv "$otherAdmin/saved" "$otherAdmin/commondir"
checkLink "$relative"
for link in commondir gitdir; do
  mv "$otherAdmin/$link" "$otherAdmin/saved"
  ln -s saved "$otherAdmin/$link"
  if checkLink "$relative" 2> /dev/null; then exit 1; fi
  rm "$otherAdmin/$link"
  printf '%s' "$(cat "$otherAdmin/saved")" > "$otherAdmin/$link"
  checkLink "$relative"
  printf '%32768s' x > "$otherAdmin/$link"
  if checkLink "$relative" 2> "$HOME/link.err"; then exit 1; fi
  grep -Fq "oversized or invalid $link" "$HOME/link.err"
  mv "$otherAdmin/saved" "$otherAdmin/$link"
done
mv "$legacy/.git" "$HOME/original-link"
printf '%s\0extra\n' "$(cat "$HOME/original-link")" > "$legacy/.git"
if checkLink "$legacy" 2> /dev/null; then exit 1; fi
printf 'gitdir: %32768s\n' x > "$legacy/.git"
if checkLink "$legacy" 2> "$HOME/link.err"; then exit 1; fi
grep -Fq 'oversized or invalid .git' "$HOME/link.err"
# An absolute pointer into the right repository but the wrong worktree.
printf 'gitdir: %s\n' "$otherAdmin" > "$legacy/.git"
if checkLink "$legacy" 2> /dev/null; then exit 1; fi
rm "$legacy/.git"
ln -s "$HOME/original-link" "$legacy/.git"
if checkLink "$legacy" 2> /dev/null; then exit 1; fi
rm "$legacy/.git"
git init -q "$legacy"
if checkLink "$legacy" 2> /dev/null; then exit 1; fi

# Omarchy's ga can visit an existing worktree. Neither that nor asking for help should
# grant trust to the mise config in a folder we haven't reviewed.
(
  cd "$second"
  DOTFILESPATH="$repo" bash --noprofile --norc -ic '
    mise() { echo "$*" >> "$HOME/mise.log"; }
    source "$DOTFILESPATH/bash/dotfiles.bash"
    ga --help > /dev/null && ga linux-feature && pwd -P
  ' < /dev/null > "$HOME/ga.out"
  test "$(cat "$HOME/ga.out")" = "$linuxPath"
  test ! -e "$HOME/mise.log"
)

# A clean parent and a recorded gitlink don't preserve local submodule work.
(
  git clone -q "$HOME/origin.git" "$HOME/parent"
  cd "$HOME/parent"
  git -c protocol.file.allow=always submodule add -q "$HOME/seed" 'child module'
  git -c protocol.file.allow=always submodule add -q "$HOME/seed" objects
  g commit -qm 'add submodule'
  git worktree add -q --detach "$HOME/with modules"
  copy="$HOME/with modules"
  git -C "$copy" -c protocol.file.allow=always submodule update -q --init
  git -C "$copy" config 'submodule.child module.ignore' all
  checkModules() {
    bash "$repo/skills/clean-up-merged-pr/checks.sh" worktree "$(git rev-parse HEAD)" refs/remotes/origin/main "$copy" > "$HOME/modules.out"
  }
  checkModules
  moduleAdmin=$(git -C "$copy/child module" rev-parse --absolute-git-dir)
  mkdir "$HOME/nested-failure"
  cat > "$HOME/nested-failure/git" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == -C && $2 == */'child module' && $3 == rev-list ]]; then exit 11; fi
PATH=${PATH#*:}
exec git "$@"
EOF
  chmod +x "$HOME/nested-failure/git"
  echo retained > "$copy/child module/.env"
  if PATH="$HOME/nested-failure:$PATH" checkModules 2> "$HOME/nested.err"; then exit 1; else test "$?" = 2; fi
  grep -q 'Incomplete file checks' "$HOME/modules.out"
  grep -Fq '.env' "$HOME/modules.out"
  rm "$copy/child module/.env"
  mkdir "$moduleAdmin/rebase-merge"
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -Fq 'child module/rebase-merge' "$HOME/modules.out"
  rmdir "$moduleAdmin/rebase-merge"
  git -C "$copy/child module" worktree add -q --detach "$HOME/dependent module"
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -Fq "$HOME/dependent module" "$HOME/modules.out"
  git -C "$copy/child module" worktree remove "$HOME/dependent module"
  checkModules
  echo local-value > "$copy/child module/.env"
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -Fq '.env' "$HOME/modules.out"
  rm "$copy/child module/.env"
  echo changed >> "$copy/child module/file"
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -Fq 'module/file' "$HOME/modules.out"
  g -C "$copy/child module" commit -qam 'not on upstream'
  git -C "$copy" add 'child module'
  g -C "$copy" commit -qm 'record local gitlink'
  git branch recorded "$(git -C "$copy" rev-parse HEAD)"
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -Fq "$(git -C "$copy/child module" rev-parse HEAD)" "$HOME/modules.out"
  git -C "$copy" submodule deinit -q -- 'child module'
  if checkModules; then exit 1; else test "$?" = 1; fi
  grep -q 'Unchecked submodule storage' "$HOME/modules.out"
  # Standalone clones have no main-copy exemption. Check the nested reflog
  # after switching away from a detached commit with no branch or tag.
  echo local-value > .env
  git -C 'child module' -c protocol.file.allow=always submodule add -q "$HOME/seed" nested
  nested='child module/nested'
  git -C "$nested" switch -q --detach
  g -C "$nested" commit --allow-empty -qm 'nested temporary work'
  saved=$(git -C "$nested" rev-parse HEAD)
  git -C "$nested" switch -q --detach 'HEAD^'
  if bash "$repo/skills/clean-up-merged-pr/checks.sh" clone - refs/remotes/origin/main "$HOME/parent" > "$HOME/modules.out"; then
    exit 1
  else
    test "$?" = 1
  fi
  grep -Fq '!! .env' "$HOME/modules.out"
  grep -Fq "$saved" "$HOME/modules.out"
)

# Exercise the macOS plist tools and Time Machine only inside the throwaway home.
if [[ "$(/usr/bin/uname -s)" == Darwin ]]; then
  export TEST_OS=Darwin
  rm "$HOME/bin/plutil"
  store="$HOME/Test Volume/.Spotlight-V100"
  mkdir -p "$store"
  plutil -create xml1 "$store/VolumeConfiguration.plist"
  plutil -insert Exclusions -json "$(cat "$HOME/privacy.json")" "$store/VolumeConfiguration.plist"
  checkExclusions
  rm "$HOME/bin/tmutil"
  bash "$repo/ai/worktrees.sh" > "$HOME/setup.out"
  /usr/bin/tmutil isexcluded "$HOME/.ai-worktrees" | grep '^\[Excluded\]' > /dev/null
fi

echo "Worktree tests passed"
