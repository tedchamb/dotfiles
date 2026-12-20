# Additional cleanup procedures

Follow the safety and names rules in [the skill](SKILL.md).

## Other authors

**A copy of someone else's pull request.** Always ask the user before running
code from it, even in a container or VM. If you can't verify the author is the
signed-in user on that GitHub host, treat it as someone else's. Offer a review
without running code. Until the user explicitly approves the commands,
environment and head commit in chat, review only text on GitHub, without a
checkout. Give any agents the same limits.

For an approved local run, use `git clone --no-checkout --no-local` so the copy
shares no files with this repository. Record `realpath 'COPY'` once it exists,
and from then on write `COPY` as that. Even if the clone has the commit, check
step 1's `headRefOid` again before running code. Stop if you can't verify it;
ask again if it changed. If the approved commit isn't there, as
with a fork, fetch `refs/pull/PR/head` from the base repository into the clone.
If you fetch, stop on failure and ask again if `git -C 'COPY' rev-parse FETCH_HEAD`
differs from the approved SHA. Check out only the approved SHA, detached.
Once an agent or a test has used it, its code may have run, so run no git
in it: its hooks, filters and config can run that code. Start
no agent inside it: start one elsewhere and give it the copy's path, since an
agent started there loads the copy's settings, hooks and servers. Afterwards,
without going into it, since `cd` can run a shell hook such as `mise activate`
there, check that it isn't a link and that `realpath 'COPY'`, with the path
written the same way, gives what you recorded.
Before removing it, take out what you need. First stop anything the test started,
such as a server or a container, detached ones included. If you can't confirm
all writers have stopped, copy nothing. On any unresolved failure, including
running writers or linked sources, keep the clone, give its path privately
and explain what to stop or correct before retrying.
Then, for each file, give its path inside the copy as `REL`, checked as the
names rule says but relative, with
no `..` part, and a new file name of yours in a private folder you made outside the copy, as
`DEST`. Use the installed helper from outside the clone. It requires Perl
(included in Git Bash). It checks the paths and uses one exclusive handle
to create, write and verify the new file:

```bash
perl 'SKILL/copy-out.pl' 'COPY' 'REL' 'DEST'
```

If the destination is taken or invalid, retry with a new name in a private
folder outside the clone. If the source is missing, check `REL`. If the helper
can't run, verification fails or a partial file remains, keep the clone and
report any unverified destination privately. Don't remove the clone
until every requested file is verified or the user tells you to. With no one to
answer, report the retained path. Treat what you copy as untrusted, never post it word for
word. Then remove the copy as a plain folder: `rm -rf 'COPY'`, with no slash at the
end.

## Removing a worktree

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
  alone. On Windows a file held open, or a link inside, can leave part of it behind,
  even when it succeeds: check that the folder is gone, and if it isn't, say so; the
  checks passed, so nothing in it is needed.
- After removal succeeds, check each recorded folder again. The worktree path must
  still be absent and the folder's device, inode and `WorkspacePath` unchanged.
  Skip shared caches and folders still in use by Xcode, a build or a test. If in
  doubt, skip the folder and say why. Remove only verified folders by exact path.

## Restoring branches

Report the pull request's link, what you checked and removed, any worktree you left
   and whose it is to remove, and where the base branch is now. Give each branch you
   deleted with its last commit, and how to bring it back, also for a session that
   checks it out again: `git fetch 'BASE_REMOTE' pull/PR/head:refs/heads/BRANCH` here, and on
   GitHub, after that, `git push origin 'HEADREFOID:refs/heads/HEADREFNAME'`, or Restore
   branch on the pull request's page. For a fork, use `git branch 'BRANCH' SHA` while
   the commit is still here.

For a local branch with no pull request, use `git branch BRANCH SHA`.

## Explicit inventory

D. **When asked,** before listing or removing anything, run step 1's scoped
   `origin` fetch unless it succeeded in this phase (a pre-merge fetch never
   counts after merging). This is required even
   if A listed nothing or `FETCH_HEAD` is recent. Stop on failure. Resolve
   `DEFAULT` again after fetching. Take every worktree but the main checkout and yours, every other
   local branch, marked ones included, and each branch in `refs/remotes/origin` but
   `DEFAULT`. Find each one's pull request as in C. A detached worktree whose commit
   `DEFAULT` already has, such as a review copy, has no pull request of its own. Run no
   git in it unless you made it, and list it as not checked, since removing it deletes
   whatever it holds unseen. If the user, told that, names it to be removed: if, as far
   as you know, no one else's pull request has been checked out in it, run step 2's
   checks in it first, and if they find anything, say what and ask again; otherwise
   remove it unchecked, as the user knows it wasn't checked. For another,
   `gh pr list --repo 'OWNER/REPO' --state merged --search 'SHA' --json number,author,headRefName,headRefOid`
   lists those that contain its commit and the one whose merge commit it is: keep one
   whose head has the commit (`git merge-base --is-ancestor 'SHA' HEADREFOID`). Clean up
   each of your merged pull requests with steps 1 to 5. List the worktrees that aren't
   yours to remove, each with whose it is if you know, its pull request and what step 2
   found, and ask once before removing any; for a desktop app session's, offer to
   archive the session instead. Run no git in one whose pull request is someone else's
   (step 2). Leave the branches and worktrees of pull requests closed without merging:
   list them, say whether the base branch already has their changes, and ask.
