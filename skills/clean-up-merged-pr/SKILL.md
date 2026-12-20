---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. It can also clean up all of the user's own merged pull requests in a repository at once. Use when the user says a pull request was merged, after opening or merging one, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

The commands are for bash: Git Bash on Windows.

Delete nothing until the checks in steps 1 to 3 pass. If one fails, stop and say what
you found.

Never delete the default branch, a branch any pull request merges into, an open pull
request's branch, or the worktree you're working in, on this machine or on GitHub.

Branch names come from whoever made the branch. Before a name goes into any command,
read it as text: it must match `^[A-Za-z0-9_./-]+$` and not start with `-`. Then put it
in single quotes, and where a command takes any ref, give the branch's full name, such
as `'refs/heads/BRANCH'` or `'refs/remotes/origin/BASE'`: git reads a tag of the same
name first. A worktree path must have no `'`, and a commit must be 40 hexadecimal
characters. Leave anything else alone and say so.

1. **The pull request is merged.** Get its details, by number or branch name:

   ```bash
   gh pr view PR --json state,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository
   ```

   If `state` isn't `MERGED`, stop. Then run `git fetch origin`, unless you just have,
   and if `headRefOid` isn't in this clone (`git cat-file -e 'HEADREFOID^{commit}'`
   fails), `git fetch origin pull/PR/head`.

2. **No work is only here.** Find where the branch is checked out:

   ```bash
   git worktree list --porcelain
   ```

   - The local branch is at `headRefOid` or behind it: `git merge-base --is-ancestor
     'refs/heads/BRANCH' HEADREFOID`. Otherwise it has commits that were never pushed
     to the pull request.
   - The worktree that has the branch checked out has no changes: `git -C 'WORKTREE'
     status --porcelain` prints nothing. No rebase, merge, cherry-pick or bisect is
     under way in it: the folder `git -C 'WORKTREE' rev-parse --absolute-git-dir` names
     has no `rebase-merge`, `rebase-apply`, `MERGE_HEAD`, `CHERRY_PICK_HEAD` or
     `BISECT_LOG`.
   - Nothing in the worktree is kept only there. Removing it deletes the files git
     ignores, which `git -C 'WORKTREE' status --porcelain --ignored` lists on its `!!`
     lines. Build output and downloaded packages, such as `node_modules/`, `target/`,
     `build/`, `dist/`, `bin/` and `obj/`, can go, and so can a file the same as the
     main checkout's at the same path (`cmp -s`). Anything else, such as `.env` or
     `.claude/settings.local.json`, may be the only copy. So may a change to a tracked
     file git was told to overlook, which `git -C 'WORKTREE' ls-files -v | grep -E '^(S|[a-z]) '`
     lists. List what you find and ask.

3. **The merge kept the branch's changes.** If the base branch already has the pull
   request's head commit (`git merge-base --is-ancestor HEADREFOID
   'refs/remotes/origin/BASE'`), it kept everything. Otherwise a squash or rebase merge
   made new commits, so compare the lines the pull request changed with the lines the
   merge changed. This prints nothing when they match:

   ```bash
   lines() { grep -E '^[+-]' | grep -vE '^(\+\+\+|---) ' | sort; }
   diff <(git diff -U0 MERGECOMMIT^ MERGECOMMIT | lines) \
     <(git diff -U0 "$(git merge-base HEADREFOID MERGECOMMIT^)" HEADREFOID | lines)
   ```

   This works for a squash merge and for a merge commit. If the pull request was merged by
   rebasing several commits, compare from the commit before the first of them instead of
   `MERGECOMMIT^`. If the base branch had merged other changes to the same lines in the
   meantime, the lines can differ for that reason: look at the difference and say what it
   is.

4. **Remove the worktree and branch.** If the main checkout has the branch, switch it
   to the base branch and leave its build files alone. For a separate worktree:

   - Leave a worktree that's in use, and say so. An agent's session works in its folder
     between commands without holding it open, so no process check alone can tell:
     - A worktree you made in this session for your own work is free once you're done
       with it.
     - If an agent app you can ask, such as Claude's desktop app through its session
       tools, has a session whose folder (`cwd`) is the worktree, the worktree is in use
       unless that session is archived. List archived sessions too, and enough of them.
     - A worktree in a folder where such an app keeps its sessions' worktrees, such as
       `.claude/worktrees/`, is in use if you can't ask that app.
     - Otherwise, it's in use while a process works in it. On macOS and Linux, it's free
       only if this prints nothing and succeeds:

       ```bash
       P=$(cd 'WORKTREE' && pwd -P) &&
         lsof -b -a -d cwd -Fn 2>/dev/null | awk -v p="n$P" '$0 == p || index($0, p "/") == 1'
       ```

       On Windows, the move below tells.
   - On macOS, wait for builds and tests in that worktree to finish. Before removing
     it, check only the immediate subfolders of `~/Library/Developer/Xcode/DerivedData`.
     Skip symbolic links, including a linked `info.plist`. For each folder, run
     `plutil -extract WorkspacePath raw -o - "$dir/info.plist"`. The `.xcodeproj` or
     `.xcworkspace` it names must exist and its resolved path must start with the
     worktree's physical path **followed by a slash**. Record each matching folder's
     exact path, device and inode, and `WorkspacePath`. A project name alone can
     match builds in several worktrees.
   - Remove it. On Windows, first move it aside, if nothing is at
     `WORKTREE.removing`: `git worktree move 'WORKTREE' 'WORKTREE.removing'`. If that
     fails, a process has it open: leave it. Then run `git worktree remove` on the path
     it's at. If that fails, stop and leave DerivedData alone. Move it back if nothing
     is at its old path, check where it is with `git worktree list --porcelain`, and say.
   - After removal succeeds, check each recorded folder again. The worktree path must
     still be absent and the folder's device, inode and `WorkspacePath` unchanged.
     Skip shared caches and folders still in use by Xcode, a build or a test. If in
     doubt, skip the folder and say why. Remove only verified folders by exact path.

   Then delete the local branch with `git branch -D 'BRANCH'`. It needs `-D`, because
   git doesn't count a squash-merged branch as merged; step 3 checked that it is.

5. **Delete the remote branch without asking.** Skip this step for a fork
   (`isCrossRepository` is true). Check that `origin` fetches from and pushes
   only to the repository in the PR URL. Never delete the base branch or the
   repository's default branch, an open pull request's branch, or a branch another pull
   request merges into: `gh pr list --state open --head 'BRANCH' --json number` and
   `gh pr list --state all --base 'BRANCH' --limit 1 --json number` both list none.

   Use the PR's `headRefName` for `BRANCH` and its `headRefOid` for `HEADREFOID`.
   Check `git ls-remote --heads origin 'refs/heads/BRANCH'`. If the branch is
   already gone, there's nothing to do. Only if that exact ref still points to
   `HEADREFOID`, delete it:

   ```bash
   git push --delete --force-with-lease='refs/heads/BRANCH:HEADREFOID' origin 'refs/heads/BRANCH'
   ```

   The lease prevents deletion if someone pushes between the check and the
   delete. If the branch moved, a check is inconclusive or the push fails,
   leave the branch alone and say why. Never retry without the lease.

6. **Update the base branch.** In the main checkout, if it's on the base branch with no
   changes, run `git pull --ff-only`. Otherwise leave it, and say so.

7. Report what you checked and removed, and where the base branch is now. Give each
   branch you deleted on GitHub with its pull request and head commit, which bring it
   back, also for a session that checks it out again: `git fetch origin pull/PR/head`,
   then `git push origin 'HEADREFOID:refs/heads/BRANCH'`, or Restore branch on the pull
   request's page.

## All of your merged pull requests at once

Run this yourself after you open or merge a pull request, while you wait for its reviews
and checks, and when asked to clean up stale branches or worktrees. Skip it if `origin`
isn't on GitHub.

When you run it yourself, ask nothing and don't wait. Leave anything in doubt and
anything that needs the user's approval to run, clean up at most five pull requests, and
leave the main checkout alone: don't switch its branch or update it.

A. **Look here first.** Run `git fetch --prune origin`. `git symbolic-ref --short
   refs/remotes/origin/HEAD` gives the default branch as `DEFAULT`, such as
   `origin/main` (run `git remote set-head origin --auto` if it fails). Leave out the
   default branch, the main checkout and its branch, and your own worktree and its
   branch. The candidates are:

   - each local branch whose upstream is gone, as when GitHub deleted it on merge:
     `git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads` shows
     `[gone]`. Its worktree, if it's checked out in one, goes with it.
   - each worktree whose session an agent app you can ask says is archived, and its
     branch. Claude's desktop app lists archived sessions with their pull request.
   - when asked, every other worktree and local branch, and each branch in
     `refs/remotes/origin` but `DEFAULT`.

   Drop each worktree in use, by step 4's rules, and its branch. If no candidates are
   left, stop: so far no GitHub call was needed.

B. **Find each candidate's pull request.** Use the one the app gave, if it did. A
   branch's is found by its name, or its upstream's name:

   ```bash
   gh pr list --state all --head 'NAME' --json number,state,author,url,headRefOid,baseRefName,mergeCommit,isCrossRepository \
     --jq '.[] | [.number, .state, .author.login, .url, .headRefOid, .baseRefName, .mergeCommit.oid, .isCrossRepository] | @tsv'
   ```

   A detached worktree's is found by its commit. `gh pr list --state merged --search 'SHA'
   --json number,state,author,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository`
   lists those that contain it and the one whose merge commit it is: keep one whose head
   has the commit (`git merge-base --is-ancestor 'SHA' HEADREFOID`). One whose commit
   `DEFAULT` already has needs no pull request: steps 2 and 4 are enough.

   Keep merged pull requests from this repository (`isCrossRepository` false) whose
   author is you (`gh api user --jq .login`, once). If several match, keep the one whose
   head the branch is at or behind. Leave a candidate with an open pull request or none.

C. **Clean up** each with steps 1 to 5 above, using what A and B found: no second fetch
   or lookup of the default branch. Do step 2's checks first. For a detached worktree,
   check its commit where step 2 checks the branch. For a branch that's only on GitHub,
   skip the checks of what's here. Delete nothing for a pull request whose steps 1 to 3
   don't all pass. When you run it yourself, leave a worktree that step 2 would ask
   about, and stop after five pull requests cleaned up: those you leave don't count.

D. **Report.** When you run it yourself, say nothing if you removed nothing. Otherwise,
   say in a line what you removed, with step 7's way back for each branch deleted on
   GitHub. Don't measure what you leave. When asked, also list what you left and why.

E. **Pull requests closed without merging:** leave their branches and worktrees. Only
   when asked, list them, say whether the base branch already has their changes, and ask.
