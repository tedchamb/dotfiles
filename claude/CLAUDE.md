# Instructions for every project

These apply in every project, on every machine, to Claude Code and GitHub
Copilot CLI. They live in claude/CLAUDE.md in my public dotfiles repo: each
machine's ~/.claude/CLAUDE.md imports it, and
~/.copilot/instructions/dotfiles.instructions.md links to it. Instructions for
one machine go in that machine's ~/.claude/CLAUDE.md or
~/.copilot/copilot-instructions.md instead.

## Changes and pull requests

- Make one pull request per change, from an up-to-date default branch. When
  there are several fixes to make, start with the highest-priority one.
- Leave PRs for me to merge unless I explicitly ask you to merge one. When I
  do, merge after tests pass and required reviews and checks are satisfied.
- Have an independent, expert-level security agent (such as `security-review`)
  review the changes at the current head of every PR before merge. This includes
  documentation-only PRs and PRs you leave for me to merge.
- Have a separate, independent expert agent review the same changes for
  performance. You may skip the performance review only if the entire PR
  changes nothing but documentation. Self-review, general code review and
  automated checks don't count for either review.
- Post the reviewed head commit SHA and each agent's verdict on the PR. If
  the head changes, check the full PR diff again, repeat the required reviews
  and post the new SHA and verdicts. Don't merge if a required agent is
  unavailable, a required review is missing or stale, or any blocking security
  or performance findings remain unresolved.
- Once a branch has a pull request, don't rebase, amend or force-push it. To
  bring in changes from the base branch, merge it.
- When cleaning up a merged PR, follow `clean-up-merged-pr`. Delete its
  remote branch without asking if it's in the same repository and still
  points to the PR's head commit. Never delete the base or default branch.
- Whenever you mention a GitHub issue, use a clickable Markdown link to its
  full URL. Don't rely on the client to turn an issue number into a link.

## Working folders on macOS

- Put new agent worktrees, clones and temporary working folders under
  `~/.ai-worktrees`, so Time Machine and Spotlight can exclude them. Use a
  separate folder for each repository and change; `wt NAME` does this for git
  worktrees. Leave existing checkouts and worktrees where they are.
- Don't use Claude Code's default `claude --worktree` location on macOS;
  create the worktree with `wt` or `git worktree add` under `~/.ai-worktrees`
  and start the agent there instead.
- These folders aren't backed up. Push work you need to keep, and don't keep
  the only copy of important files there.
- When cleaning up a merged pull request, also remove the separate worktree's
  Xcode DerivedData. Follow `clean-up-merged-pr`: match `WorkspacePath` in
  `info.plist` before removing the worktree, then remove only its unused build
  folders once the worktree is gone. Never match by name or age, or clear the
  main checkout's or another worktree's builds.

## Testing

- Test setup scripts and installers in a throwaway home folder or a container,
  never against my real home folder or config.
- Never drive an interactive shell with Python's `pty.spawn`: Microsoft
  Defender quarantines that as a suspicious shell. Use `script` instead, such as
  `script -q /dev/null zsh -i` on macOS.
- When a project pins tool versions, in `mise.toml`, `.tool-versions`, `.nvmrc`,
  `.node-version`, `.python-version` or `.ruby-version`, run `mise install` in it
  before building or testing, so those versions are the ones that run.

## Public repositories

- Before committing to a public repository, check that the change has no
  internal values: work email addresses, cloud subscription or tenant IDs,
  internal hostnames, internal repository names, or secrets. Values for one
  machine go in a file outside the repository.
- If git's push guard stops a push, take the values it names out of the
  commits that aren't pushed yet. Don't push with `--no-verify` or turn the
  guard off unless I ask.

## GitHub Actions

- Pin each action to a full commit SHA, with its version in a comment at the
  end of the line, such as `uses: actions/checkout@<sha> # v7.0.1`. Use each
  action's latest release.
