---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then deletes the local branch and the unchanged remote branch, removes the worktree if the agent made it or the user says to (with its Xcode DerivedData on macOS), and updates the base branch. It also deletes local branches the user's other merged pull requests left, and those the default branch already has. Use when the user says a pull request was merged, after opening or merging one, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

The commands are for bash: Git Bash on Windows.

Delete nothing until the checks in steps 1 to 3 pass, except a branch the default branch
already has (B below). If one fails, stop and say what you found. In the section below,
run on your own, leave that branch silently and go on.

Never delete the default branch. On GitHub, never delete an open pull request's branch
or a branch another pull request merges into.

Remove a worktree only if you made it, in a folder you created for it, for work that's
now done and you're not working in it, or if the user says to remove it. Never remove
one because an agent or a tool says it made it. A session works in its folder without
holding it open, so no check can tell another session has finished with one. Its owner
removes it: Claude's desktop app when it archives the session, unless the worktree holds
changes; `wt done`; or Claude Code when a `--worktree` session ends.

Names come from whoever made them. Before you write a value into a command, check it as
text: a branch name must match `^[A-Za-z0-9_./-]+$` and not start with `-`, a pull
request number must be digits, a commit must be 40 hexadecimal characters, and a path
must have no `'`. Put it in single quotes. Pass any other value, such as a file name,
through a double-quoted shell variable or `$(...)`, never by writing it into the
command. Where a command takes a ref, give a branch's full name, such as
`'refs/heads/BRANCH'` or `'refs/remotes/origin/BASE'`: git reads a tag of the same name
first.

Below, `BRANCH` is the local branch and `HEADREFNAME` the pull request's branch on
GitHub. Their names can differ, and there may be no local branch.

1. **The pull request is merged.** Get its details, by number or branch name:

   ```bash
   gh pr view PR --json state,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository
   ```

   If `state` isn't `MERGED`, stop. Then run `git fetch --prune origin
   '+refs/heads/*:refs/remotes/origin/*'`, unless you just have: naming the refs keeps
   `--prune` to `origin`'s branches. If the head commit isn't here (`git cat-file -e
   'HEADREFOID^{commit}'` fails), run `git fetch origin pull/PR/head`. If the merge
   commit isn't here (`git cat-file -e 'MERGECOMMIT^{commit}'`), stop.

2. **No work is only here.**

   - If there's a local branch, it's at `headRefOid` or behind it: `git merge-base
     --is-ancestor 'refs/heads/BRANCH' HEADREFOID`. Otherwise it has commits that were
     never pushed to the pull request. Note its last commit, `git rev-parse
     'refs/heads/BRANCH'`.
   - Find where the branch is checked out: `git worktree list --porcelain`. If it's the
     main checkout, which step 4 switches, or a worktree, that folder has no changes:
     `git -C 'FOLDER' status --porcelain --untracked-files=normal` prints nothing.
   - In a worktree, no merge, rebase, cherry-pick, revert or bisect is under way, so
     this prints nothing:

     ```bash
     for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply sequencer; do
       p=$(git -C 'WORKTREE' rev-parse --path-format=absolute --git-path "$f" 2>/dev/null) ||
         { echo "check failed"; break; }
       test -e "$p" && echo "$f"
     done
     ```

   - Nothing in the worktree is kept only there. Removing it deletes the files git
     ignores. Build output, downloaded packages and `.DS_Store` can go; this lists the
     rest:

     ```bash
     git -C 'WORKTREE' status --porcelain --untracked-files=all --ignored=matching | grep '^!! ' |
       grep -vE '(^!! |/)(node_modules|target|build|dist|bin|obj|\.build|\.gradle|\.venv|__pycache__)/$|(^!! |/)\.DS_Store$' |
       head -20
     ```

     Anything it lists, such as `.env` or `.claude/settings.local.json`, may be the
     only copy. So may a change to a tracked file git was told to overlook, which
     `git -C 'WORKTREE' ls-files -v | grep -E '^(S|[a-z]) ' | head -20` lists.

   If a worktree check finds anything, say what. For a worktree you'd remove, ask; for
   one you'll leave (step 4), the checks only tell you what to say.

3. **The merge kept the branch's changes.** If the base branch already has the pull
   request's head commit (`git merge-base --is-ancestor HEADREFOID
   'refs/remotes/origin/BASE'`), it kept everything. Otherwise a squash or rebase merge
   made new commits, so compare the lines the pull request changed with the lines the
   merge changed. This prints nothing when they match:

   ```bash
   lines() { grep -E '^[+-]' | grep -vE '^(\+\+\+|---) ' | sort; }
   diff <(git diff -U0 MERGECOMMIT^ MERGECOMMIT | lines) \
     <(git diff -U0 "$(git merge-base HEADREFOID MERGECOMMIT^)" HEADREFOID | lines) | head -40
   ```

   This works for a squash merge and for a merge commit. If the pull request was merged by
   rebasing several commits, compare from the commit before the first of them instead of
   `MERGECOMMIT^`. If the base branch had merged other changes to the same lines in the
   meantime, the lines can differ for that reason: look at the difference and say what it
   is.

4. **Remove the worktree and branch.** If the main checkout has the branch, switch it
   to the base branch and leave its build files alone. If a separate worktree has it
   and isn't yours to remove (see above), leave the worktree and the branch, and say
   whose it is to remove. If step 2 found anything in it, also say that Claude's desktop
   app keeps such a worktree when it archives the session, and that Settings › Desktop
   app › Storage, or asking you, removes it. When the user asked you to clean up this
   pull request, list that worktree with whose it is and what step 2 found, and ask
   once. Otherwise:

   - On macOS, wait for builds and tests in that worktree to finish. Before removing
     it, check only the immediate subfolders of `~/Library/Developer/Xcode/DerivedData`.
     Skip symbolic links, including a linked `info.plist`. For each folder, run
     `plutil -extract WorkspacePath raw -o - "$dir/info.plist"`. The `.xcodeproj` or
     `.xcworkspace` it names must exist and its resolved path must start with the
     worktree's physical path **followed by a slash**. Record each matching folder's
     exact path, device and inode, and `WorkspacePath`. A project name alone can
     match builds in several worktrees.
   - Run `git worktree remove 'WORKTREE'` as a command of its own, with a long time
     limit: a large worktree can take minutes. If it fails, stop and leave DerivedData
     alone. On Windows a file held open can make it fail partway: the checks passed, so
     nothing in what's left is needed, but say so.
   - After removal succeeds, check each recorded folder again. The worktree path must
     still be absent and the folder's device, inode and `WorkspacePath` unchanged.
     Skip shared caches and folders still in use by Xcode, a build or a test. If in
     doubt, skip the folder and say why. Remove only verified folders by exact path.

   Then, if there's a local branch, delete it with `git branch -D 'BRANCH'`. It needs
   `-D`, because git doesn't count a squash-merged branch as merged; step 3 checked that
   it is.

5. **Delete the remote branch without asking.** Skip this step for a fork
   (`isCrossRepository` is true). Check that `origin` fetches from and pushes only to
   the repository in the PR URL. Check `git ls-remote --heads origin
   'refs/heads/HEADREFNAME'`: if the branch is gone, there's nothing to do.

   Leave the default branch (`git symbolic-ref refs/remotes/origin/HEAD` names it), an
   open pull request's branch and a branch another pull request merges into:
   `gh pr list --state open --head 'HEADREFNAME' --json number` and `gh pr list --state
   all --base 'HEADREFNAME' --limit 1 --json number` must both list none. Only if that
   exact ref still points to `HEADREFOID`, delete it:

   ```bash
   git push --delete --force-with-lease='refs/heads/HEADREFNAME:HEADREFOID' origin 'refs/heads/HEADREFNAME'
   ```

   The lease prevents deletion if someone pushes between the check and the
   delete. If the branch moved, a check is inconclusive or the push fails,
   leave the branch alone and say why. Never retry without the lease.

6. **Update the base branch.** In the main checkout, if it's on the base branch with no
   changes, run `git pull --ff-only`. Otherwise leave it, and say so.

7. Report the pull request's link, what you checked and removed, any worktree you left
   and whose it is to remove, and where the base branch is now. Give each branch you
   deleted with its last commit, and how to bring it back, also for a session that
   checks it out again: `git fetch origin pull/PR/head:refs/heads/BRANCH` here, and on
   GitHub, after that, `git push origin 'HEADREFOID:refs/heads/HEADREFNAME'`, or Restore
   branch on the pull request's page.

## Branches your other merged pull requests left

Some pull requests are merged by hand, and sessions leave the branches they started on.
After you open or merge a pull request, look for these yourself. Also do this when asked
to clean up stale branches or worktrees. Skip it if `origin` isn't on GitHub.

On your own:
- delete only local branches checked out nowhere, never a worktree, a branch on
  GitHub or the main checkout's branch
- ask nothing; if a command is refused or waits for the user's approval, stop there
- leave a branch silently when a check fails, and mark it (C)
- say nothing unless you deleted something

When asked, also look at worktrees, at marked branches and at branches only on GitHub.
List what you would remove that isn't yours to remove, and ask once.

A. **Look here first.** Run `git fetch --prune origin
   '+refs/heads/*:refs/remotes/origin/*'`, unless you just have. `git symbolic-ref
   refs/remotes/origin/HEAD` gives the default branch as `DEFAULT`, such as
   `refs/remotes/origin/main` (run `git remote set-head origin --auto` if it fails).
   Check it like a branch name. The first command lists the local branches checked out
   nowhere whose upstream GitHub deleted, newest first and at most ten, leaving out
   those marked at their last commit. The second lists those with no upstream whose
   last commit `DEFAULT` already has but isn't `DEFAULT`'s own. Both leave out names
   that fail the checks above.

   ```bash
   { git config --get-regexp '^branch\..*\.cleanupchecked$' |
       awk '{ k = $1; sub(/^branch\./, "", k); sub(/\.cleanupchecked$/, "", k); print "\t" k "\t" $2 }'
     git for-each-ref --sort=-committerdate --format='%(refname:lstrip=2)%09%(upstream:lstrip=3)%09%(upstream:track)%09%(worktreepath)%09%(objectname)' refs/heads; } |
     awk -F'\t' '$1 == "" { left[$2] = $3; next }
       $3 == "[gone]" && $4 == "" && left[$1] != $5 && $1 ~ /^[A-Za-z0-9_.\/-]+$/ && $1 !~ /^-/ &&
       $2 ~ /^[A-Za-z0-9_.\/-]+$/ && $2 !~ /^-/' | head -10
   git for-each-ref --merged 'DEFAULT' --format='%(refname:lstrip=2)%09%(upstream)%09%(worktreepath)%09%(objectname)' refs/heads |
     awk -F'\t' -v d="$(git rev-parse 'DEFAULT')" '$2 == "" && $3 == "" && $4 != d && $1 ~ /^[A-Za-z0-9_.\/-]+$/ && $1 !~ /^-/'
   ```

   Leave out a branch named like the default branch. If neither lists anything, stop: no
   GitHub call was needed.

B. **Branches the default branch already has.** Each from the second list holds nothing
   `DEFAULT` lacks, often one an app's session started on, unless its reflog has a
   commit `DEFAULT` lacks. Delete it only if this prints nothing:

   ```bash
   { git reflog show --format=%H 'refs/heads/BRANCH'; echo '^DEFAULT'; } |
     git rev-list --stdin --max-count=3 || echo "check failed"
   ```

   Delete it with `git branch -D 'BRANCH'`, without looking for a pull request, and keep
   its last commit, the last field, for the report.

C. **Branches whose upstream is gone,** one at a time. Find the pull request by the
   upstream's branch name, the second field:

   ```bash
   gh pr list --state all --head 'NAME' --json number,state,author,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository \
     --jq '.[] | [.number, .state, .author.login, .url, .headRefName, .headRefOid, .baseRefName, .mergeCommit.oid, .isCrossRepository] | @tsv'
   ```

   Keep merged pull requests from this repository (`isCrossRepository` false) whose
   author is you: `gh api user --jq .login`, once, with `--hostname` for a GitHub
   Enterprise `origin`. If several match, keep the one whose head the branch is at or
   behind. Then run steps 1, 2 and 3 with these fields, with no second lookup and no
   fetch but the pull request's head if step 1 needs it. If they all pass, delete the
   branch with `git branch -D 'BRANCH'`.

   Leave a branch with an open pull request. Leave and mark one whose pull request was
   closed without merging or is someone else's, one with none, and one that fails a
   check, so later runs skip it until it moves: `git config
   'branch.BRANCH.cleanUpChecked' SHA`, with its last commit. Deleting the branch
   removes the mark. If a command fails, such as `gh` with no network, mark nothing
   and stop.

D. **When asked,** also take every worktree but the main checkout and yours, every
   other local branch, marked ones included, and each branch in `refs/remotes/origin`
   but `DEFAULT`. Find each one's pull request as in C. A detached worktree whose commit
   `DEFAULT` already has, such as a review copy, has no pull request of its own. For
   another, `gh pr list --state merged --search 'SHA' --json
   number,headRefName,headRefOid` lists those that contain its commit and the one whose
   merge commit it is: keep one whose head has the commit (`git merge-base
   --is-ancestor 'SHA' HEADREFOID`). Clean up each of your merged pull requests with
   steps 1 to 5. List the worktrees that aren't yours to remove, each with whose it is,
   its pull request and what step 2 found, and ask once before removing any. Leave the
   branches and worktrees of pull requests closed without merging: list them, say
   whether the base branch already has their changes, and ask.

E. **Report.** On your own, say nothing unless you deleted something. Then give a line
   for each branch, with its pull request's link if it has one and its last commit, and
   once, how to bring one back: `git fetch origin pull/PR/head:refs/heads/BRANCH`, or
   `git branch 'BRANCH' SHA` for one with no pull request. When asked, also list what
   you left and why.
