#!/usr/bin/env bash
# Run from the trusted main checkout. No argument authorizes removal.
set -eEuo pipefail
export LC_ALL=C GIT_OPTIONAL_LOCKS=0
trap 'echo "Check failed; remaining checks are incomplete" >&2; exit 2' ERR
skill=$(cd "$(dirname "$0")" && pwd -P)
status=0
fail() { printf 'Check failed: %s\n' "$1" >&2; exit 2; }
report() {
  if [[ -n $2 ]]; then
    printf '%s:\n%s\n' "$1" "$2"
    status=1
  fi
}

# A patch-id match ignores whitespace and position. Require the exact replayed tree.
alreadyKept() {
  local c=$1 ref copies match tree changes
  if git rev-parse -q --verify "$c^2" >/dev/null; then
    changes=$(git diff-tree --cc --no-commit-id "$c") && [[ -z $changes ]]
    return
  fi
  for ref in "$head" "$default"; do
    [[ $ref != - ]] || continue
    copies=$(git log --no-show-signature --cherry-mark --left-only --no-merges \
      --format='%m %H' "$ref...$c" "^$c^" 2>/dev/null | sed -n 's/^= //p') || continue
    for match in $copies; do
      tree=$(git merge-tree --write-tree --merge-base="$c^" "$match^" "$c" 2>/dev/null) &&
        [[ $tree == "$(git rev-parse "$match^{tree}")" ]] && return 0
    done
  done
  return 1
}

filter() {
  local commit count=0
  while read -r commit; do
    if alreadyKept "$commit"; then continue; fi
    printf '%s\n' "$commit"
    count=$((count + 1))
    if (( count == $1 )); then
      # Stop replaying immediately but drain rev-list so pipefail still catches Git errors.
      cat >/dev/null
      break
    fi
  done
}

branchCheck() {
  local branch=$1 limit=$2 out
  [[ $branch =~ ^[A-Za-z0-9_./-]+$ && $branch != -* ]] || fail "invalid branch"
  out=$({
    git reflog show --format=%H "refs/heads/$branch" || exit 2
    printf '%s\n' "refs/heads/$branch" "^$default"
    if [[ $head != - ]]; then printf '^%s\n' "$head"; fi
  } | git rev-list --stdin | filter "$limit")
  report "Branch $branch: local commits" "$out"
}

cloneCommits() {
  local path=$1
  shift
  {
    git -C "$path" reflog show --all --format=%H || exit 2
    echo HEAD
    git -C "$path" for-each-ref --format='%(objectname)' refs/heads refs/tags refs/stash
  } | git -C "$path" rev-list "$@" --stdin
}

folderCheck() {
  local kind=$1 path=$2 admin f out name
  local exclude=(--not --remotes)
  printf '== %s: %s ==\n' "$kind" "$path"
  [[ -d $path && ! -L $path ]] || fail "missing or linked folder"
  if [[ $kind == worktree ]]; then
    bash "$skill/check-worktree.sh" "$path"
    exclude+=(--branches --tags)
  else
    [[ -d $path/.git && ! -L $path/.git ]] || fail "not a standalone clone"
  fi
  [[ $(git -C "$path" rev-parse --show-toplevel) -ef $path ]] || fail "wrong checkout"
  admin=$(git -C "$path" rev-parse --absolute-git-dir)
  if [[ $kind == clone ]]; then
    out=$(git -C "$path" worktree list --porcelain | awk '/^worktree / && ++n>1')
    report "Linked worktrees depending on this clone" "$out"
  fi
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply sequencer; do
    if [[ -e $admin/$f ]]; then report "Operation in progress" "$f"; fi
  done
  out=$(git -C "$path" status --porcelain --untracked-files=all --ignored=matching |
    awk '/^!! / {
      if ($0 !~ /(^!! |\/)(node_modules|target|build|dist|bin|obj|\.build|\.gradle|\.venv|__pycache__)\/$|(^!! |\/)\.DS_Store$/ && ++i<=20) print
      next
    } ++n<=20 {print}')
  report "Changes, untracked or ignored files" "$out"
  out=$(git -C "$path" ls-files -v | awk '/^(S|[a-z]) / && ++n<=20')
  report "Skip-worktree or assume-unchanged files" "$out"
  if [[ $head != - ]]; then exclude+=("$head"); fi
  if [[ $kind == worktree ]]; then
    out=$({ git -C "$path" reflog show --format=%H HEAD || exit 2; echo HEAD; } |
      git -C "$path" rev-list "${exclude[@]}" --stdin | filter 3)
    if name=$(git -C "$path" symbolic-ref -q HEAD); then
      branches+=("${name#refs/heads/}")
    elif [[ $? != 1 ]]; then fail "can't read worktree branch"; fi
  else
    if [[ ${SHOW_ALL_COMMITS:-0} == 1 ]]; then
      local codes
      if cloneCommits "$path" "${exclude[@]}" |
          awk 'NR==1 {print "Local commits:"} {print} END {if (NR) exit 10}'; then
        return 0
      else
        codes=("${PIPESTATUS[@]}")
        [[ ${codes[0]} == 0 && ${codes[1]} == 10 ]] || fail "can't list clone commits"
        status=1
        return 0
      fi
    fi
    out=$(cloneCommits "$path" "${exclude[@]}" |
      awk 'NR<=3; END {if (NR>3) print NR-3 " more: rerun with SHOW_ALL_COMMITS=1"}')
  fi
  report "Local commits" "$out"
}

[[ $# -ge 4 ]] || fail "expected mode, PR head or -, default ref and target"
mode=$1 head=$2 default=$3
shift 3
if [[ $mode != clone ]]; then
  [[ $default == refs/remotes/origin/?* ]] || fail "invalid default ref"
  git cat-file -e "$default^{commit}"
fi
if [[ $head != - ]]; then
  [[ $head =~ ^[0-9a-f]{40}$ ]] || fail "invalid head"
  if [[ $mode != clone ]]; then git cat-file -e "$head^{commit}"; fi
fi
branches=()
case $mode in
  before)
    [[ $head != - && $1 =~ ^[a-zA-Z0-9_./-]+$ && $1 != -* ]] || fail "invalid PR head or branch"
    branches=("$1" "$head" "$default")
    main=$(git rev-parse --show-toplevel)
    registered=$(git for-each-ref --format='%(refname)%09%(worktreepath)' "refs/heads/$1" |
      awk -F'\t' -v ref="refs/heads/$1" '$1 == ref {sub(/^[^\t]*\t/, ""); print}')
    shift
    if [[ ${1:-} == --pr ]]; then
      [[ $# -ge 4 ]] || fail "missing PR metadata"
      branches+=("$1" "$2" "$3" "$4")
      shift 4
    fi
    if [[ -n $registered && ! $registered -ef $main ]]; then
      for path in "$@"; do
        if [[ $path -ef $registered ]]; then registered=; break; fi
      done
      [[ -z $registered ]] || fail "PR worktree not checked: $registered"
    fi
    for path in "$@"; do folderCheck worktree "$path"; done
    echo '== Local branches =='
    if bash "$skill/check-branches.sh" "${branches[@]}"; then :
    elif [[ $? == 1 ]]; then status=1
    else fail "remaining branches unchecked"; fi
    ;;
  branch|first)
    [[ $# == 1 ]] || fail "expected one branch"
    if [[ $mode == first ]]; then branchCheck "$1" 1; else branchCheck "$1" 3; fi
    ;;
  worktree|clone)
    for path in "$@"; do folderCheck "$mode" "$path"; done
    ;;
  *) fail "unexpected check mode" ;;
esac
exit "$status"
