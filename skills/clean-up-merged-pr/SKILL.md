---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. It can also clean up all of the user's own merged pull requests in a repository at once. Use when the user says a pull request was merged, after merging one, when starting a change, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

Delete nothing until the checks in steps 1 to 3 pass. If one fails, stop and say what
you found.

Never delete the default branch, a branch any pull request merges into, an open pull
request's branch, or the worktree you're working in, on this machine or on GitHub. Branch names come from whoever made the branch, so use one in a command only if
it passes `git check-ref-format --branch`, matches `^[A-Za-z0-9._/-]+$` and doesn't
start with `-`, and put it in single quotes. Leave any other branch alone and say so.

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
   - Removing the worktree also deletes the files git ignores. `git -C 'WORKTREE' status
     --porcelain --ignored` lists them on its `!!` lines. Build output and downloaded
     packages, such as `node_modules/`, `target/`, `build/`, `dist/`, `bin/` and `obj/`,
     can go. Anything else, such as `.env` or `.claude/settings.local.json`, may be the
     only copy: list it and ask.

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

   - Leave a worktree that's in use, and say so. If you can't tell, it's in use.
     - A worktree an agent app made for a session, such as Claude Code's
       `.claude/worktrees/NAME`, is in use unless the app says that session is archived
       or has ended.
     - On Windows, `git worktree move 'WORKTREE' 'WORKTREE.removing'` fails while a
       process has the folder, or a file in it, open. If it moves, use the new path from
       here on.
     - On macOS and Linux, `lsof -b -a -d cwd -Fn 2>/dev/null | grep -F -- 'WORKTREE'`
       finds a process working in it. Without `lsof`, you can't tell.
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
   repository's default branch (`gh repo view OWNER/REPO --json defaultBranchRef`).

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

Use this when starting a change, after merging a pull request, or when asked to clean up
stale branches or worktrees. It cleans up what your own merged pull requests in this
repository left: worktrees and local branches on this machine, and branches on GitHub.
Skip it if `origin` isn't on GitHub.

1. **Look here first.** Run `git fetch --prune origin`. `git symbolic-ref --short
   refs/remotes/origin/HEAD` gives the default branch as `DEFAULT`, such as
   `origin/main` (run `git remote set-head origin --auto` if it fails). The candidates
   are:

   - each worktree in `git worktree list --porcelain` but the main checkout
   - each local branch, and each branch in `git for-each-ref refs/remotes/origin`

   Keep only those with commits the default branch doesn't have:
   `git rev-list --count 'DEFAULT..REF'` isn't 0, where `REF` is the branch, or a
   worktree's commit. The rest hold nothing more than the default branch. If none are
   left, stop: there's nothing to clean up.

2. **List the pull requests once.**

   ```bash
   gh pr list --state merged --author @me --limit 1000 \
     --json number,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository \
     --jq '.[] | select(.isCrossRepository | not) | [.number, .headRefName, .headRefOid, .baseRefName, .mergeCommit.oid] | @tsv'
   gh pr list --state all --limit 1000 --json state,headRefName,baseRefName \
     --jq '.[] | .baseRefName, (select(.state == "OPEN") | .headRefName)' | sort -u
   ```

   The first lists your merged pull requests. The second lists the branch names in use:
   every pull request's base and every open pull request's branch. Leave those.

3. **Match the candidates.**

   - A branch, local or on GitHub, matches your merged pull request whose `headRefName`
     is its name, or a local branch's upstream name.
   - A detached worktree matches by its commit. `gh pr list --state merged --author @me
     --search 'SHA' --json number,headRefOid` lists the pull requests that contain it,
     and also the one whose merge commit it is. Keep one whose head has the commit:
     `git merge-base --is-ancestor 'SHA' HEADREFOID`.
   - Leave anything that matches nothing, and anything named in step 2's second list.

4. **Clean up** each matched pull request with steps 1 to 5 above, using the list's
   fields instead of looking it up again. Skip what this machine doesn't have: with no
   local branch, there's no branch to check or delete. For a detached worktree, check
   its commit where step 2 checks the branch. Delete nothing for a pull request whose
   steps 1 to 3 don't all pass. Do at most five, and say how many are left. Then run
   step 6 once.

5. **Report** it in a line or two, as step 7 says, with what you left and why, such as
   an open session's worktree and its size.

Leave the branches and worktrees of pull requests closed without merging. Only when
asked to clean up stale branches or worktrees, list them, say whether the base branch
already has their changes, and ask.
