---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. It can also clean up every merged pull request at once. Use when the user says a pull request was merged, after merging one, before starting a change, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

Delete nothing until the checks in steps 1 to 3 pass. If one fails, stop and say what
you found.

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

   - The local branch's last commit, `git rev-parse BRANCH`, is `headRefOid` or one of its
     ancestors: `git merge-base --is-ancestor BRANCH HEADREFOID`. Otherwise it has commits
     that were never pushed to the pull request.
   - The worktree that has the branch checked out has no changes: `git -C WORKTREE status
     --porcelain` prints nothing.

3. **The merge kept the branch's changes.** A squash or rebase merge makes new commits, so
   compare the lines the pull request changed with the lines the merge changed. This prints
   nothing when they match:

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

   - On macOS, wait for builds and tests in that worktree to finish. Before removing
     it, check only the immediate subfolders of `~/Library/Developer/Xcode/DerivedData`.
     Skip symbolic links, including a linked `info.plist`. For each folder, run
     `plutil -extract WorkspacePath raw -o - "$dir/info.plist"`. The `.xcodeproj` or
     `.xcworkspace` it names must exist and its resolved path must start with the
     worktree's physical path **followed by a slash**. Record each matching folder's
     exact path, device and inode, and `WorkspacePath`. A project name alone can
     match builds in several worktrees.
   - Run `git worktree remove WORKTREE`. If it fails, stop and leave DerivedData alone.
   - After removal succeeds, check each recorded folder again. The worktree path must
     still be absent and the folder's device, inode and `WorkspacePath` unchanged.
     Skip shared caches and folders still in use by Xcode, a build or a test. If in
     doubt, skip the folder and say why. Remove only verified folders by exact path.

   Then delete the local branch with `git branch -D BRANCH`. It needs `-D`, because
   git doesn't count a squash-merged branch as merged; step 3 checked that it is.

5. **Delete the remote branch without asking.** Skip this step for a fork
   (`isCrossRepository` is true). Check that `origin` fetches from and pushes
   only to the repository in the PR URL. Never delete the base branch or the
   repository's default branch (`gh repo view OWNER/REPO --json defaultBranchRef`).

   Use the PR's `headRefName` for `BRANCH` and its `headRefOid` for `HEADREFOID`.
   Check `git ls-remote --heads origin "refs/heads/BRANCH"`. If the branch is
   already gone, there's nothing to do. Only if that exact ref still points to
   `HEADREFOID`, delete it:

   ```bash
   git push --delete --force-with-lease="refs/heads/BRANCH:HEADREFOID" origin "refs/heads/BRANCH"
   ```

   The lease prevents deletion if someone pushes between the check and the
   delete. If the branch moved, a check is inconclusive or the push fails,
   leave the branch alone and say why. Never retry without the lease.

6. **Update the base branch.** In the main checkout, if it's on the base branch with no
   changes, run `git pull --ff-only`. Otherwise leave it, and say so.

7. Report what you checked and removed, and where the base branch is now.

## Every merged pull request at once

Use this before starting a change, or when asked to clean up stale branches or
worktrees. It finds what merged pull requests left on this machine and in the
repository, then runs the steps above for each of them.

1. Run `git fetch --prune origin`, then list the repository's pull requests once:

   ```bash
   gh pr list --state all --limit 1000 --json number,state,headRefName,headRefOid,isCrossRepository
   ```

2. Match each of these to its pull request:

   - each worktree in `git worktree list --porcelain` but the main checkout, by its
     branch, or by its commit when it's detached
   - each local branch, by its name or its upstream's name
   - each branch in `git ls-remote --heads origin`, by name, only to a pull request
     from this repository whose `headRefOid` it still points to

   When a name doesn't match, find the pull request by commit:
   `gh pr list --state all --search SHA` lists the ones that contain it. Leave a commit
   that no pull request contains: it was never pushed to one.

3. Leave anything an open pull request uses, and any worktree that a running process or
   an open agent session works in. On macOS and Linux, `lsof -a -d cwd` lists each
   process's working folder. On Windows, check the command lines in
   `Get-CimInstance Win32_Process`. If you can't tell, leave it and say so.

4. Run steps 1 to 5 for each merged pull request, with what it matched. For a detached
   worktree, check its commit where step 2 checks the branch. Delete nothing for a pull
   request whose checks fail. Then run step 6 once.

5. Leave the branches and worktrees of pull requests closed without merging. List them,
   say whether the base branch already has their changes, and ask.

6. Report what you removed, what you left and why.
