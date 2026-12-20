---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. Use when the user says a pull request was merged, or asks to clean up a merged branch or worktree.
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
