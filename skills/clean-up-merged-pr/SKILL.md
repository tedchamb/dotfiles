---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. It can also clean up all of the user's own merged pull requests in a repository at once. Use when the user says a pull request was merged, after merging one, when starting a change, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

The commands are for bash: Git Bash on Windows.

Delete nothing until the checks in steps 1 to 3 pass. If one fails, stop and say what
you found.

Never delete the default branch, a branch any pull request merges into, an open pull
request's branch, or the worktree you're working in, on this machine or on GitHub.

Branch names come from whoever made the branch. Before a name goes into any command,
read it as text: it must match `^[A-Za-z0-9._/-]+$` and not start with `-`. Then put it
in single quotes. A worktree path must have no `'`, and a commit must be 40 hexadecimal
characters. Leave anything else alone and say so.

1. **The pull request is merged.** Get its details, by number or branch name:

   ```bash
   gh pr view PR --json state,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository
   ```

   If `state` isn't `MERGED`, stop. Then run `git fetch origin`, and if `headRefOid` isn't
   in this clone, `git fetch origin pull/PR/head`.

2. **No work is only here.** Find where the branch is checked out:

   ```bash
   git worktree list --porcelain
   ```

   - The local branch's last commit, `git rev-parse 'BRANCH'`, is `headRefOid` or one of
     its ancestors: `git merge-base --is-ancestor 'BRANCH' HEADREFOID`. Otherwise it has
     commits that were never pushed to the pull request.
   - The worktree that has the branch checked out has no changes: `git -C 'WORKTREE'
     status --porcelain` prints nothing.
   - Nothing in the worktree is kept only there. Removing it deletes the files git
     ignores, which `git -C 'WORKTREE' status --porcelain --ignored` lists on its `!!`
     lines. Build output and downloaded packages, such as `node_modules/`, `target/`,
     `build/`, `dist/`, `bin/` and `obj/`, can go. Anything else, such as `.env` or
     `.claude/settings.local.json`, may be the only copy. So may a change to a tracked
     file git was told to overlook: `git -C 'WORKTREE' ls-files -v` marks one with `S` or
     a lowercase letter. List what you find and ask.

3. **The merge kept the branch's changes.** If the base branch already has the pull
   request's head commit (`git merge-base --is-ancestor HEADREFOID 'origin/BASE'`), it
   kept everything. Otherwise a squash or rebase merge made new commits, so compare the
   lines the pull request changed with the lines the merge changed. This prints nothing
   when they match:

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

   - Leave a worktree that's in use, and say so. If you can't tell, it's in use.
     - If you can ask an agent app about its sessions, as with Claude's desktop app's
       session tools, a session there that isn't archived is using it.
     - On Windows, `git worktree move 'WORKTREE' 'WORKTREE.removing'` fails while a
       process has the folder, or a file in it, open. If it moves, use the new path from
       here on, and if the removal then fails, move it back.
     - On macOS and Linux, `lsof -b -a -d cwd -Fn 2>/dev/null | grep -F -- "n$(cd
       'WORKTREE' && pwd -P)"` finds a process working in it. Without `lsof`, you can't
       tell.
   - On macOS, wait for builds and tests in that worktree to finish. Before removing
     it, check only the immediate subfolders of `~/Library/Developer/Xcode/DerivedData`.
     Skip symbolic links, including a linked `info.plist`. For each folder, run
     `plutil -extract WorkspacePath raw -o - "$dir/info.plist"`. The `.xcodeproj` or
     `.xcworkspace` it names must exist and its resolved path must start with the
     worktree's physical path **followed by a slash**. Record each matching folder's
     exact path, device and inode, and `WorkspacePath`. A project name alone can
     match builds in several worktrees.
   - Run `git worktree remove 'WORKTREE'`. If it fails, stop and leave DerivedData alone.
   - After removal succeeds, check each recorded folder again. The worktree path must
     still be absent and the folder's device, inode and `WorkspacePath` unchanged.
     Skip shared caches and folders still in use by Xcode, a build or a test. If in
     doubt, skip the folder and say why. Remove only verified folders by exact path.

   Then delete the local branch with `git branch -D 'BRANCH'`. It needs `-D`, because
   git doesn't count a squash-merged branch as merged; step 3 checked that it is.

5. **Delete the remote branch without asking.** Skip this step for a fork
   (`isCrossRepository` is true). Check that `origin` fetches from and pushes
   only to the repository in the PR URL. Never delete the base branch or the
   repository's default branch (`gh repo view OWNER/REPO --json defaultBranchRef`), or
   a branch another pull request merges into:
   `gh pr list --state all --base 'BRANCH' --limit 1 --json number` lists none.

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
   back: `git push origin 'HEADREFOID:refs/heads/BRANCH'`, or Restore branch on the pull
   request's page.

## All of your merged pull requests at once

Run this yourself when you start a change in a repository and after you merge a pull
request, and when asked to clean up stale branches or worktrees. Skip it if `origin`
isn't on GitHub.

When you run it yourself, ask nothing and don't wait. Leave anything in doubt, say so in
the report, clean up at most five pull requests, and leave the main checkout alone: don't
switch its branch or update it. When asked, also look at branches that are only on
GitHub, with no limit, and ask about what you'd otherwise leave.

A. **Look here first.** Run `git fetch --prune origin`. `git symbolic-ref --short
   refs/remotes/origin/HEAD` gives the default branch as `DEFAULT`, such as
   `origin/main` (run `git remote set-head origin --auto` if it fails). The candidates
   are:

   - each worktree in `git worktree list --porcelain` but the main checkout and yours
   - each local branch with an upstream (when asked, every local branch), from
     `git for-each-ref --format='%(refname:short) %(upstream:short)' refs/heads`, but the
     default branch and the main checkout's
   - when asked, each branch in `git for-each-ref refs/remotes/origin` but `DEFAULT`

   Drop each worktree in use, by the checks in step 4 above (on Windows, moving it
   straight back), and its branch. If no candidates are left, stop.

B. **Find each candidate's pull request.** A branch's is found by its name, or its
   upstream's name:

   ```bash
   gh pr list --state all --head 'NAME' --json number,state,author,url,headRefOid,baseRefName,mergeCommit,isCrossRepository
   ```

   A detached worktree's is found by its commit. `gh pr list --state merged --search 'SHA'
   --json number,state,author,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository`
   lists those that contain it and the one whose merge commit it is: keep one whose head
   has the commit (`git merge-base --is-ancestor 'SHA' HEADREFOID`).

   Keep merged pull requests from this repository (`isCrossRepository` false) whose
   author is you (`gh api user --jq .login`). If several match, keep the one whose head
   the branch is at or behind. Leave a candidate with an open pull request or none.

C. **Clean up** each with steps 1 to 5 above, using what step B found. For a detached
   worktree, check its commit where step 2 checks the branch. For a branch that's only on
   GitHub, skip the checks of what's here. Delete nothing for a pull request whose steps
   1 to 3 don't all pass. When you run it yourself, leave a worktree that step 2 would
   ask about, and stop after five pull requests cleaned up: those you leave don't count.

D. **Report** what you removed in a line, with step 7's way back for each branch deleted
   on GitHub, and what you left and why, such as a worktree an open session works in,
   with its size.

E. **Pull requests closed without merging:** leave their branches and worktrees. Only
   when asked, list them, say whether the base branch already has their changes, and ask.
