#!/usr/bin/env bash
# Called by checks.sh after ownership and top-level registration checks.
set -euo pipefail
export LC_ALL=C GIT_OPTIONAL_LOCKS=0
fail() { printf 'File check failed: %s\n' "$1" >&2; exit 2; }

plainPath() {
  local parent=$1 rel=$2
  while [[ $rel == */* ]]; do
    parent=$parent/${rel%%/*}
    [[ ! -L $parent ]] || return 1
    rel=${rel#*/}
  done
  [[ ! -L $parent/$rel ]]
}

sameFile() {
  local from=$1 to=$2 rel=$3
  [[ -f $from/$rel && -f $to/$rel ]] || return 1
  plainPath "$from" "$rel" && plainPath "$to" "$rel" || return 1
  if cmp -s "$from/$rel" "$to/$rel"; then return 0
  elif [[ $? == 1 ]]; then return 1
  else fail "cannot compare $(printf '%q' "$rel")"; fi
}

files() {
  local path=$1 peer=$2 prefix=$3 entry name code old n=0 ignored=0
  # Each nested checkout has its own scan; the parent still checks gitlink changes.
  git -C "$path" status --porcelain -z --untracked-files=all --ignored=matching --ignore-submodules=dirty |
    while IFS= read -r -d '' entry; do
      code=${entry:0:2}
      name=${entry:3}
      if [[ $code == '!!' ]]; then
        if (( ignored >= 20 )); then
          if (( ignored == 20 )); then echo "Additional ignored paths not checked in $path"; fi
          ignored=21
          continue
        fi
        if [[ -z $prefix ]]; then
          case /$name in
            */node_modules/|*/target/|*/build/|*/dist/|*/bin/|*/obj/|*/.build/|*/.gradle/|*/.venv/|*/__pycache__/|*/.DS_Store) continue ;;
          esac
          if [[ -n $peer ]] && sameFile "$path" "$peer" "$name"; then continue; fi
        fi
        ignored=$((ignored + 1))
      else
        if [[ $code == *[RC]* ]]; then
          IFS= read -r -d '' old || fail "incomplete rename"
          name="$old -> $name"
        fi
        n=$((n + 1))
        if (( n == 21 )); then echo "Additional changes omitted in $path"; fi
        if (( n > 20 )); then continue; fi
      fi
      printf '%s %q\n' "$code" "$prefix$name"
    done
}

inspect() {
  local path=$1 admin=$2 peer=$3 prefix=$4 entries meta name sub dir top commits found f hidden=0
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply sequencer; do
    if [[ -e $admin/$f ]]; then printf 'Operation in progress: %s%s\n' "$prefix" "$f"; fi
  done
  if [[ -n $prefix && -d $admin/worktrees ]]; then
    git -C "$path" worktree list --porcelain |
      awk '/^worktree / && ++n>1 {print "Dependent submodule " $0}'
  fi
  entries=$(git -C "$path" -c core.quotePath=false ls-files -v --stage |
    awk '$2 == "160000" || (/^(S|[a-z]) / && ++n<=21)')
  while IFS=$'\t' read -r meta name; do
    [[ -n $meta ]] || continue
    if [[ $meta == [Sa-z]* ]]; then
      hidden=$((hidden + 1))
      if (( hidden <= 20 )); then printf 'Hidden changes possible: %s%q\n' "$prefix" "$name"
      elif (( hidden == 21 )); then echo "Additional hidden paths omitted in $path"; fi
    fi
    [[ $meta == ?' 160000 '* ]] || continue
    [[ -n $name && $name != \"* ]] || fail "cannot verify quoted submodule path"
    sub=$path/$name
    plainPath "$path" "$name" || fail "linked submodule folder: $sub"
    if [[ ! -e $sub/.git && ! -L $sub/.git ]]; then
      if [[ -d $sub ]]; then
        found=$(find "$sub" -mindepth 1 -maxdepth 1 -print -quit)
        if [[ -n $found ]]; then printf 'Unregistered submodule files: %s\n' "$sub"; fi
      fi
      continue
    fi
    [[ -f $sub/.git && ! -L $sub/.git && ! -L $admin/modules ]] || fail "unverified submodule link: $sub"
    dir=$(git rev-parse --resolve-git-dir "$sub/.git")
    [[ $dir == "$admin/modules/"* && ! -e $dir/commondir ]] || fail "unexpected submodule registration: $sub"
    top=$(git -C "$sub" rev-parse --show-toplevel)
    [[ $top -ef $sub ]] || fail "wrong submodule checkout: $sub"
    inspected+=("$dir")
    inspect "$top" "$dir" '' "$prefix$name/"
    # A gitlink in the parent doesn't publish an object to the submodule remote.
    commits=$(git -C "$sub" rev-list -n 4 HEAD --all --reflog --not --remotes |
      awk 'NR<=3; NR==4 {print "\tMore local commits omitted; in this trusted submodule run: git rev-list HEAD --all --reflog --not --remotes"}')
    if [[ -n $commits ]]; then
      printf 'Submodule %s%s: local commits\n' "$prefix" "$name"
      printf '%s\n' "$commits" | bash "$(dirname "$0")/commit-details.sh" "$sub"
    fi
  done <<< "$entries"
  files "$path" "$peer" "$prefix"
}

[[ $# == 3 ]] || fail "expected checkout type, path and Git directory"
peer=''
if [[ $1 == worktree ]]; then
  peer=$(git rev-parse --show-toplevel)
  [[ $(git rev-parse --absolute-git-dir) -ef $(git rev-parse --git-common-dir) ]] ||
    fail "run from the primary checkout, not a sibling"
  [[ ! $peer -ef $2 ]] || fail "run from the main checkout, not the worktree being checked"
fi
inspected=("$3")
inspect "$2" "$3" "$peer" ''

# Deinitialized and removed modules can still have their only Git data here.
stores() {
  local objects
  find "$1" -mindepth 1 -name objects -prune -print0 |
    while IFS= read -r -d '' objects; do
      if [[ -f $objects/HEAD && -d $objects/objects ]]; then
        # A submodule itself named "objects".
        stores "$objects"
      else
        printf 'storage\t%q\n' "${objects%/objects}"
      fi
    done
}
[[ ! -L $3/modules ]] || fail "linked module storage"
if [[ -d $3/modules ]]; then
  {
    printf 'checked\t%q\n' "${inspected[@]}"
    stores "$3/modules"
  } | awk -F'\t' '$1 == "checked" { seen[$2]=1; next } !seen[$2] {print "Unchecked submodule storage: " $2}'
fi
