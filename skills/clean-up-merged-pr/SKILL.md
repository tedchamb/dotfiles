---
name: clean-up-merged-pr
description: Cleans up after a pull request is merged. It checks that the merge kept the branch's changes and that no work is left only on this machine, then removes the worktree (including its Xcode DerivedData on macOS), the local branch and the unchanged remote branch, and updates the base branch. It can also clean up all of the user's own merged pull requests in a repository at once. Use when the user says a pull request was merged, after opening or merging one, or when asked to clean up merged or stale branches or worktrees.
---

# Clean up after a pull request is merged

The commands are for bash: Git Bash on Windows.

Delete nothing until the checks in steps 1 to 3 pass. If one fails, stop and say what
you found. When you run this on your own (below), leave that pull request and go on.

Never delete the default branch, a branch any pull request merges into, an open pull
request's branch, or the worktree you're working in, on this machine or on GitHub.

Names come from whoever made them. Put into a command only a branch name, worktree path
or commit you've read as text and checked: a branch name must match
`^[A-Za-z0-9_./-]+$` and not start with `-`, a path must have no `'`, and a commit must
be 40 hexadecimal characters. Put no other text from git's or `gh`'s output into a
command, such as a file name. Put names and paths in single quotes, and where a command
takes any ref, give a branch's full name, such as `'refs/heads/BRANCH'` or
`'refs/remotes/origin/BASE'`: git reads a tag of the same name first. Leave anything
else alone and say so.

Below, `BRANCH` is the local branch and `HEADREFNAME` the pull request's branch on
GitHub. Their names can differ.

1. **The pull request is merged.** Get its details, by number or branch name:

   ```bash
   gh pr view PR --json state,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository
   ```

   If `state` isn't `MERGED`, stop. Then run `git fetch origin`, unless you just have.
   If `headRefOid` isn't in this clone (`git cat-file -e 'HEADREFOID^{commit}'` fails),
   run `git fetch origin pull/PR/head`. If the merge commit isn't here either, stop.

2. **No work is only here.** Find where the branch is checked out:

   ```bash
   git worktree list --porcelain
   ```

   - The local branch is at `headRefOid` or behind it: `git merge-base --is-ancestor
     'refs/heads/BRANCH' HEADREFOID`. Otherwise it has commits that were never pushed
     to the pull request.
   - The worktree that has the branch checked out has no changes: `git -C 'WORKTREE'
     status --porcelain --untracked-files=normal` prints nothing. No rebase, merge,
     cherry-pick or bisect is under way in it: the folder `git -C 'WORKTREE' rev-parse
     --absolute-git-dir` names has no `rebase-merge`, `rebase-apply`, `MERGE_HEAD`,
     `CHERRY_PICK_HEAD` or `BISECT_LOG`.
   - Nothing in the worktree is kept only there. Removing it deletes the files git
     ignores. Build output and downloaded packages, such as `node_modules/`, `target/`,
     `build/`, `dist/`, `bin/` and `obj/`, can go. This lists the rest:

     ```bash
     git -C 'WORKTREE' status --porcelain --untracked-files=normal --ignored | grep '^!! ' |
       grep -vE '(^!! |/)(node_modules|target|build|dist|bin|obj)/$' | head -20
     ```

     Anything it lists, such as `.env` or `.claude/settings.local.json`, may be the
     only copy. So may a change to a tracked file git was told to overlook, which
     `git -C 'WORKTREE' ls-files -v | grep -E '^(S|[a-z]) ' | head -20` lists. If either
     lists anything, say what and ask.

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

   - Leave a worktree that's in use, and say so. A worktree you made in this session for
     your own work is free once you're done with it. For any other:
     - Leave one in a folder where an agent app keeps its sessions' worktrees, such as
       `.claude/worktrees/`. A session works there between commands without holding the
       folder open, so no check here can tell it has ended. Claude's desktop app removes
       a session's worktree when it archives the session, and Settings › System ›
       Storage removes those of inactive sessions.
     - Any other is in use while a process works in it. On macOS and Linux, it's free
       only if this prints nothing and succeeds, which it can't without `lsof`. For
       several worktrees, run `lsof` once.

       ```bash
       P=$(cd 'WORKTREE' && pwd -P) && L=$(lsof -b -a -d cwd -Fn 2>/dev/null; true) && [ -n "$L" ] &&
         printf '%s\n' "$L" | P="$P" awk '$0 == "n" ENVIRON["P"] || index($0, "n" ENVIRON["P"] "/") == 1'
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
   - Remove it, as a command of its own with a long time limit: a large worktree can
     take minutes. On Windows, first move it aside. If something is at
     `WORKTREE.removing` already, leave the worktree. Otherwise run `git worktree move
     'WORKTREE' 'WORKTREE.removing'`, and if that fails, a process has it open: leave
     it. Then run `git worktree remove` on the path it's at. If that fails, stop and
     leave DerivedData alone. Move it back if nothing is at its old path, check where it
     is with `git worktree list --porcelain`, and say.
   - After removal succeeds, check each recorded folder again. The worktree path must
     still be absent and the folder's device, inode and `WorkspacePath` unchanged.
     Skip shared caches and folders still in use by Xcode, a build or a test. If in
     doubt, skip the folder and say why. Remove only verified folders by exact path.

   Then note the local branch's last commit and delete it with `git branch -D 'BRANCH'`.
   It needs `-D`, because git doesn't count a squash-merged branch as merged; step 3
   checked that it is.

5. **Delete the remote branch without asking.** Skip this step for a fork
   (`isCrossRepository` is true). Check that `origin` fetches from and pushes only to
   the repository in the PR URL. Check `git ls-remote --heads origin
   'refs/heads/HEADREFNAME'`: if the branch is gone, there's nothing to do.

   Never delete the base branch or the repository's default branch, an open pull
   request's branch, or a branch another pull request merges into: `gh pr list --state
   open --head 'HEADREFNAME' --json number` and `gh pr list --state all --base
   'HEADREFNAME' --limit 1 --json number` both list none. Only if that exact ref still
   points to `HEADREFOID`, delete it:

   ```bash
   git push --delete --force-with-lease='refs/heads/HEADREFNAME:HEADREFOID' origin 'refs/heads/HEADREFNAME'
   ```

   The lease prevents deletion if someone pushes between the check and the
   delete. If the branch moved, a check is inconclusive or the push fails,
   leave the branch alone and say why. Never retry without the lease.

6. **Update the base branch.** In the main checkout, if it's on the base branch with no
   changes, run `git pull --ff-only`. Otherwise leave it, and say so.

7. Report the pull request's link, what you checked and removed, and where the base
   branch is now. Give each branch you deleted with its last commit, which brings it
   back, also for a session that checks it out again: `git branch 'BRANCH' SHA` here,
   and on GitHub `git fetch origin pull/PR/head`, then `git push origin
   'HEADREFOID:refs/heads/HEADREFNAME'`, or Restore branch on the pull request's page.

## All of your merged pull requests at once

Run this yourself after you open or merge a pull request, while you wait for its reviews
and checks, and when asked to clean up stale branches or worktrees. Skip it if `origin`
isn't on GitHub.

When you run it yourself, ask nothing and don't wait. Leave anything in doubt and
anything that needs the user's approval to run, clean up at most five pull requests, and
leave the main checkout alone: don't switch its branch or update it.

A. **Look here first.** Run `git fetch --prune origin`, unless you just have. `git
   symbolic-ref refs/remotes/origin/HEAD` gives the default branch as `DEFAULT`, such as
   `refs/remotes/origin/main` (run `git remote set-head origin --auto` if it fails).
   List the local branches with their upstream, its state and the worktree each is
   checked out in:

   ```bash
   git for-each-ref --format='%(refname:lstrip=2)%09%(upstream)%09%(upstream:track)%09%(worktreepath)' refs/heads
   ```

   Leave out the default branch, the main checkout's and your own worktree's branches,
   and any branch checked out in a worktree that step 4 would leave. The candidates are:

   - each branch whose upstream is `[gone]`, as when GitHub deleted it on merge, with
     the worktree it's checked out in, if any.
   - each branch with no upstream, checked out nowhere, whose last commit `DEFAULT`
     already has but isn't `DEFAULT`'s own: `git merge-base --is-ancestor
     'refs/heads/BRANCH' 'DEFAULT'`, and `git rev-parse` gives them different commits.
     An app's session often leaves one behind. It holds nothing the default branch
     lacks, so delete it with `git branch -D 'BRANCH'` without looking for its pull
     request, and note its last commit for the report.
   - when asked, every other worktree and local branch, and each branch in
     `refs/remotes/origin` but `DEFAULT`.

   If no candidates are left, stop: no GitHub call was needed.

B. **Take the candidates one at a time.** Do step 2's checks first. When you run it
   yourself, leave a candidate that step 2 would ask about. Then find its pull request
   by its upstream's branch name, or its own name if it has no upstream:

   ```bash
   gh pr list --state all --head 'NAME' --json number,state,author,url,headRefOid,baseRefName,mergeCommit,isCrossRepository \
     --jq '.[] | [.number, .state, .author.login, .url, .headRefOid, .baseRefName, .mergeCommit.oid, .isCrossRepository] | @tsv'
   ```

   When asked, a detached worktree's is found by its commit. `gh pr list --state merged
   --search 'SHA' --json number,state,author,url,headRefName,headRefOid,baseRefName,mergeCommit,isCrossRepository`
   lists those that contain it and the one whose merge commit it is: keep one whose head
   has the commit (`git merge-base --is-ancestor 'SHA' HEADREFOID`). List one whose
   commit `DEFAULT` already has, and ask.

   Keep merged pull requests from this repository (`isCrossRepository` false) whose
   author is you: `gh api user --jq .login`, once, with `--hostname` for a GitHub
   Enterprise `origin`. If several match, keep the one whose head the branch is at or
   behind. Leave a candidate with an open pull request or none.

C. **Clean up** each with steps 1, 3, 4 and 5 above, using what A and B found. For a
   detached worktree, check its commit where step 2 checks the branch. For a branch
   that's only on GitHub, skip the checks of what's here. Delete nothing for a pull
   request whose steps 1 to 3 don't all pass. When you run it yourself, stop after five
   pull requests cleaned up: those you leave don't count.

D. **Report.** When you run it yourself, say nothing if you removed nothing. Otherwise,
   say in a line what you removed, with step 7's links and ways back. Don't measure what
   you leave. When asked, also list what you left and why.

E. **Pull requests closed without merging:** leave their branches and worktrees. Only
   when asked, list them, say whether the base branch already has their changes, and ask.
