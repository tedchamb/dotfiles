[![test-install](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml/badge.svg)](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml)

# dotfiles

Run `./install.sh` to install the dotfiles.

If PowerShell (`pwsh`) is not installed, the installer skips the PowerShell
profile; the other steps still run. Install PowerShell and rerun `./install.sh`
to add it. The shared profile is the same on every machine, so put functions
and settings for one machine in `~/.config/powershell/profile.ps1`, which
PowerShell also loads. It loads before the shared profile, so a function there
with the same name as a shared one is replaced: give yours another name. On
Windows, they go below the line the installer adds to PowerShell 7's profile, so
there yours win. Environment variables go in `env.local` instead, which zsh and
bash read too and which overrides what `profile.ps1` sets: see
[Environment variables](#environment-variables).

## Setting up a new machine

On macOS, Linux or WSL, run the command below. On Windows itself, without WSL, see
[Windows](#windows).

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/tedchamb/dotfiles/main/bootstrap.sh)"
```

`bootstrap.sh`:

1. on a Mac, installs [Homebrew](https://brew.sh) if it's missing, and with it
   Apple's command-line tools, which include git
2. clones this repo to `~/.dotfiles`, or updates the clone there if it's on
   `main` with no changes
3. runs `./install.sh`, which asks for your password where it needs `sudo`
4. signs you in to gh and Claude Code, if you aren't. GitHub Copilot CLI uses
   gh's sign-in, so it needs no step of its own.
5. runs `dotfiles doctor`

If the machine uses a private Go module proxy, copy the `GOPROXY` and
`GONOSUMDB` lines from another machine's `~/.config/dotfiles/env.local` to this
one's: a new machine doesn't get them by itself. See
[Environment variables](#environment-variables).

Then open a new terminal. To update the machine later, run `dotfiles update`.
You can also run the command again. To clone somewhere else, set
`DOTFILES_DIR`. A codespace doesn't need it: it clones the repo and runs
`./install.sh` itself.

On Linux, the installer installs the packages it needs from the distribution,
such as zsh and git-lfs: with apt on Debian, Ubuntu and WSL, or with pacman on
Arch. It refreshes apt's package lists only when a package needs installing,
once per setup or update. Where pacman already installed a tool that the installer would download
from GitHub, such as gh or mise, it uses that one, and on Arch it installs delta
with pacman too.

### Omarchy

[Omarchy](https://omarchy.org) sets up its shell in bash: its aliases and
functions, its themed starship prompt, mise, fzf and zoxide, and the switching
between Claude accounts. So on Omarchy the installer keeps bash as your login
shell, and doesn't install zsh, Oh My Zsh, Powerlevel10k or the powerline fonts
(Omarchy's Nerd Font has those symbols). Instead it adds a line to `~/.bashrc`,
after Omarchy's setup, that loads `bash/dotfiles.bash`. That gives bash what
Omarchy doesn't have: the `dotfiles` command, `wt`, Ctrl+X Ctrl+A and the daily
update check. `dotfiles doctor` checks bash there instead of zsh.

Omarchy's own worktree commands, `ga` and `gd`, use `wt` too, so there's one
kind of worktree: `ga NAME` starts a change as `wt NAME` does, and `gd` cleans
it up as `wt done` does. Unlike Omarchy's `ga`, this doesn't grant mise trust.
Review the worktree's config before running `mise trust` yourself.

Claude Code's notifications work in foot, Omarchy's terminal, as well as
Ghostty. Ghostty keeps Omarchy's own config; the installer says how to move it
to `~/.config/ghostty/local.ghostty` if you want the shared one.

Each Claude account you add in Omarchy has a config folder of its own, whose
settings, instructions and skills Omarchy links to `~/.claude`'s, so they get
the shared ones. Omarchy copies the MCP servers to a new account only when you
add it, so the installer adds the shared servers to each account too.
`dotfiles doctor` checks every account. After adding an account, run
`dotfiles update`.

On Omarchy, mise doesn't get a default Python (`mise/tools.omarchy.toml` has
only Node.js and uv). Omarchy puts mise's commands ahead of `/usr/bin` for the
whole session, so a default Python from mise would replace Arch's `python3`,
which Omarchy's own scripts need with its packages. Projects still get the
Python they pin.

Omarchy's desktop session doesn't read `~/.profile` unless Hyprland starts from
a login shell, so the installer also writes `~/.config/uwsm/env.d/dotfiles`,
which gives the session `DOTFILESPATH` and the variables in `env/env.sh` and
`env.local`. Apps started from the launcher or a keybinding, such as VS Code
and Claude Code, then get them too, from your next login.

To do the same by hand: clone this repo, run `./install.sh`, sign in with
`gh auth login` and `claude auth login`, and run `dotfiles doctor`.

### Windows

On Windows itself, without WSL, `install.ps1` sets up Claude Code and PowerShell 7
so far. It installs the tools those need with winget when they're missing: Git
for Windows, PowerShell 7 and jq. winget may ask you to accept its terms, and
Windows may ask for an administrator's approval. It doesn't set up git yet.

On a new machine, which has neither git nor PowerShell 7:

1. Install Git for Windows, to clone this repo with:

   ```powershell
   winget install --exact --id Git.Git --source winget
   ```

   With no winget, install App Installer, which has it, from the Microsoft
   Store. Without an administrator's approval, add `--scope user` to install Git
   for you alone, unless you'll run Claude Code as administrator.

2. Close and reopen the terminal, so it finds git.
3. Clone this repo, and run the installer in Windows PowerShell 5.1, which runs
   scripts only when you allow it. The installer installs PowerShell 7 too.
   Windows PowerShell 5.1 writes the same settings, but with wider JSON
   formatting.

   ```powershell
   git clone https://github.com/tedchamb/dotfiles.git $HOME\.dotfiles
   powershell -ExecutionPolicy Bypass -File $HOME\.dotfiles\install.ps1
   ```

4. If the machine uses a private Go module proxy, copy the `GOPROXY` and
   `GONOSUMDB` lines from another machine's `~/.config/dotfiles/env.local` to
   this one's.
5. Close and reopen the terminal, and use PowerShell 7 from now on: run `pwsh`,
   or open the PowerShell profile in Windows Terminal, which you can make its
   default in its settings.

Where git and PowerShell 7 are installed, run this in PowerShell 7 instead:

```powershell
git clone https://github.com/tedchamb/dotfiles.git $HOME\.dotfiles
& $HOME\.dotfiles\install.ps1
```

Then follow steps 4 and 5 above.

It sets up what `./install.sh` does for Claude Code, in Windows' own way:

- **Instructions:** `~/.claude/CLAUDE.md` imports `claude/CLAUDE.md`, as on the
  other machines. The import has forward slashes, which Claude Code needs on
  Windows.
- **Settings:** the shared status line and notification hook go in
  `~/.claude/settings.json`. Claude Code runs them through Git Bash, which comes
  with Git for Windows, and both read Claude Code's JSON with jq. After the
  installer installs either, close and reopen the app Claude Code runs in, such
  as Windows Terminal or VS Code, so Claude Code finds it. Without Git Bash, the
  installer skips them. Notifications work in Windows Terminal.
- **Skills:** each skill is a directory junction in `~/.claude/skills` and
  `~/.copilot/skills`. Unlike symbolic links, junctions need no Developer Mode
  or admin rights.
- **PowerShell 7's profile** gets a line at the top that runs
  `pwsh/Microsoft.PowerShell_profile.ps1`. Settings for this machine go below
  it. Windows PowerShell 5.1's own profile is left alone.
  - **A copy of the shared profile**, with or without the line above it, is
    replaced by the line, since the copy would override the shared profile and
    go stale. The copy is kept next to the profile, as
    `Microsoft.PowerShell_profile.ps1.bak`, or `.2.bak` and so on if that's
    taken.
  - **Older copies:** a copy of the shared profile as it is now always counts.
    Older ones are recognized from the repo's git history, so they aren't
    recognized without git or in a ZIP download. One that isn't recognized is
    kept below the line, and the installer warns that it defines the shared
    profile's functions again. The first version, which only sets a variable,
    counts as this machine's settings.
  - **Links:** a profile that is a link, or in a linked folder, or in a folder
    that also holds the repo's `install.sh`, as when a clone's `pwsh` folder
    links to it, may be a clone's file, so a copy in it is never replaced. With
    the shared profile's text it's left alone. Otherwise it gets the line, and
    if it holds a copy, the warning below, which says it's a link.
  - **Variables:** the copy's lines that set variables nothing shared sets
    now, such as `AzureSubscriptionId` in older versions, stay below the line,
    as this machine's settings, so a profile that OneDrive syncs keeps them on
    every PC. To share them with zsh too, move them to
    `~/.config/dotfiles/env.local`, as `export` lines.
  - **Functions defined again:** a profile with settings of its own is kept.
    The installer warns when it defines one of the shared profile's
    `function global:` functions again, such as `dotfiles`, as an old copy with
    settings added would. To replace one of them on purpose, define it as
    `function name { … }`, without `global:`.
- **`~/.config/dotfiles/env.local`,** for this machine's environment variables,
  which the profile reads after `env/env.sh`, as on the other machines. It keeps
  the Go proxy settings `env/env.sh` used to set, as described in
  [Environment variables](#environment-variables).

`.gitattributes` checks text files out with LF line endings on every machine.
Git for Windows would otherwise check them out with CRLF, and bash can't run
the scripts then. A clone made before `.gitattributes` keeps its CRLF files
until they're checked out again: with no changes in the clone, run
`git rm -r --cached -q .` and then `git reset --hard`.

To update Windows later, run `dotfiles update` in PowerShell 7, or `.\update.ps1`
in this repo. It pulls this repo, if it's on `main` with no uncommitted changes,
lists what's new on `main`, and reruns `install.ps1`. It takes no options, and
`dotfiles doctor` isn't on Windows yet. CI runs `install.ps1` twice on a Windows
runner, in both PowerShell versions, checks the result, checks that it installs
Git for Windows, PowerShell 7 and jq with a stand-in for winget, checks each kind
of PowerShell 7 profile it may find in a throwaway home, and runs `update.ps1`
against a local copy of the repo.

### macOS admin steps

After setup, run this from the dotfiles repo **as yourself**, not with `sudo`:

```bash
./admin.sh
```

It checks your account's login shell and switches it to `/bin/zsh` only if
it isn't already zsh. It then sets up and verifies the [Time Machine and
Spotlight exclusions](#macos-working-folders-and-exclusions). Only individual
commands that need admin access use `sudo`. Use `./admin.sh --check` to
check without making changes or asking for admin access.

`./install.sh --admin` runs the same script. `./install.sh --full` runs the
normal install first, then the admin steps.

## Updating a machine

Run `dotfiles update`, in zsh, bash or PowerShell, to bring this machine up to date
with GitHub. It:

1. pulls this repo, if it's on `main` with no uncommitted changes. Otherwise it
   leaves the repo as it is, and says why.
2. lists what's new on `main`
3. reruns `./install.sh`, which sets up what's new, such as a tool, a skill or
   an MCP server
4. runs `dotfiles doctor`

On Windows, it runs `update.ps1` instead, which reruns `install.ps1` and has no
doctor yet. See [Windows](#windows).

On macOS, choose when to run the [admin steps](#macos-admin-steps):

| Command | What it does |
|---|---|
| `dotfiles update` | the normal update, with a read-only check of the login shell and both exclusion lists at the end |
| `dotfiles update --admin` | run `./admin.sh` only, without pulling, reinstalling or running the rest of the doctor |
| `dotfiles update --full` | the normal update and doctor, then the admin steps in the same run |

Once a day, a new zsh or bash shell checks in the background whether `main` has new
commits on GitHub. If it has, each new shell says so, until you update:

```text
dotfiles: 3 new commits on GitHub. To get them, run: dotfiles update
```

The check runs only in a terminal, and only when the repo is on `main`. It
fetches over HTTPS, which needs no sign-in for this public repo, so it never
asks for your SSH key, even if your clone uses SSH. It updates `origin/main`,
but not your files; `dotfiles update` does that.

## Checking the setup

On macOS, Linux or WSL, run `dotfiles doctor` in zsh, bash or PowerShell to check
this machine's setup. On [Windows](#windows) outside WSL, `dotfiles doctor` isn't
available yet.

The doctor changes nothing, and for each problem it finds it says how to fix it;
most need only a rerun of `./install.sh`. It checks:

- this repo: its branch, and whether it's behind `origin/main`
- git: `~/.gitconfig` includes the shared settings, the global ignore patterns
  and delta are in effect, git has a credential helper, commits are signed
  with a key git can use, and git runs the push guard, with values to look for
- zsh: `~/.zshrc` and `~/.p10k.zsh` load the shared settings, and a new shell
  loads Oh My Zsh once, both plugins and zoxide, without errors. On Omarchy,
  bash instead: it's your login shell, `~/.bashrc` loads `bash/dotfiles.bash`,
  and a new shell has `dotfiles` and zoxide, without errors
- the tools: delta, fzf, zoxide, mise, gh and logfmtpp are on `PATH`, and run;
  zsh activates mise, mise uses the shared settings, and it has installed the
  search tools and the default Node.js, Python and uv (on Omarchy, Node.js and
  uv, and no default Python); npm's
  [release cooldown](#release-cooldown) is set
- AI tools: Claude Code and GitHub Copilot CLI are installed and signed in,
  both read the shared instructions and have the shared skills, and the AI
  shortcuts are linked
- Homebrew, on macOS: everything in `brew/Brewfile` is installed, and new
  terminals have Homebrew on `PATH`
- Ghostty: it uses the shared config, and where it's installed, it accepts it
- Terminal.app, when the doctor runs there: its default profile's font has the
  prompt's Powerline glyphs
- environment variables: zsh and PowerShell both get the ones in `env/env.sh`
  and `env.local`
- PowerShell: the profile loads without errors, has `~/.local/bin` and zoxide,
  and activates mise
- macOS: zsh is your login shell and `~/.ai-worktrees` appears in the Time
  Machine and Spotlight exclusion lists in System Settings

`dotfiles` on its own goes to this repo. CI runs `./doctor.sh` after it runs the
installer on Ubuntu, on macOS, in Ubuntu under WSL on a Windows runner, and in
the image a codespace uses when its repo has no dev container configuration
(`mcr.microsoft.com/devcontainers/universal`).

The WSL job uses Git from the git-core PPA and Git's in-memory credential
helper. It checks that the push guard blocks a sample value and that setup
prints the sign-in instructions. Only in this job does the doctor report
missing sign-ins as expected instead of warning about them.

CI also runs every Monday on main, so that a new release of something the
installer downloads, or a change to the runners or the Codespaces image, shows
up before a new machine needs the installer. When a weekly run fails, it opens
an issue, "The weekly install test fails", or comments on the one that's open.
The next weekly run that passes closes it. To do the same now, run:

```bash
gh workflow run test-install.yml -f report=true
```

GitHub turns off a public repo's weekly runs after 60 days without activity in
it. To turn them back on, run `gh workflow enable test-install.yml`.

## AI tools

The installer installs two AI coding agents on every machine, with their
official installers:

- [Claude Code](https://code.claude.com/docs) (`claude`)
- [GitHub Copilot CLI](https://docs.github.com/copilot/how-tos/copilot-cli)
  (`copilot`)

Both go in `~/.local/bin`, without `sudo`, and update themselves. A tool that is
already installed, such as from Homebrew or npm, is left alone. If a download
fails, the installer warns and goes on; `dotfiles doctor` then reports the
missing tool.

Where VS Code is installed, the installer also adds the Claude Code extension.
VS Code comes with GitHub Copilot, so it needs no extension of its own.

### macOS working folders and exclusions

The shared agent instructions put new macOS agent worktrees, clones and temporary
working folders under `~/.ai-worktrees`. Existing checkouts and worktrees stay
where they are. Don't use `claude --worktree`'s default location on macOS: use
`wt NAME`, or `git worktree add` with a path under `~/.ai-worktrees`, then start
the agent there.

Setup creates `~/.ai-worktrees`. If Time Machine isn't already skipping it,
setup adds a folder-level exclusion without `sudo`. That protects the contents
but **doesn't put the folder in System Settings**.

The [macOS admin steps](#macos-admin-steps) handle the two visible entries:

- **General > Time Machine > Options:** admin mode adds a missing fixed path
  with `sudo tmutil addexclusion -p`, then checks the list and confirms Time
  Machine excludes the folder. Your terminal needs Full Disk Access for this.
- **Spotlight > Search Privacy** (or **Spotlight Privacy**): the script uses
  `sudo` when needed to read the volume's privacy list. If it can read the
  list and the entry is missing, it opens Spotlight settings. Add the folder,
  then press Return in the terminal to recheck. `mdutil` controls indexing for
  whole volumes, not individual folders.

If macOS denies access, admin mode prints the manual steps instead of asking
again. You don't need to grant your terminal Full Disk Access to use System
Settings. In each list above where the folder is missing, click **+**, press
**Command+Shift+G**, enter `~/.ai-worktrees`, press Return, select the folder
and click **Done**.

To allow `tmutil` to add the path instead, enable the app running your terminal
in **System Settings > Privacy & Security > Full Disk Access**. Quit and reopen
that app, then run `dotfiles update --admin` again.

Admin mode succeeds only if it verifies both entries. `./install.sh`,
`dotfiles update` and `dotfiles doctor` check at the end without requesting
admin access for these lists. They print a warning with the command to run
if an entry is missing or a list can't be read. A protected Spotlight list can
still show as **unverified** after setup; that doesn't mean the entry is missing.

These working folders aren't backed up. Push work you need to keep, and don't
store the only copy of important files there.

## GitHub CLI

The installer installs the [GitHub CLI](https://cli.github.com) (`gh`) on every
machine, for `gh auth login`. GitHub Copilot CLI and GitHub's MCP server use its
sign-in.

- On Linux and WSL, it downloads gh's latest release and links it from
  `~/.local/bin`, as it does for delta, so it needs no `sudo`. Rerunning it
  updates gh.
- On macOS, `brew/Brewfile` installs it.
- If another `gh` is already on `PATH`, such as in a codespace or from apt or
  Homebrew, it uses that one.

## MCP servers

The installer gives Claude Code and GitHub Copilot CLI the same
[MCP servers](https://modelcontextprotocol.io), listed in `mcp/servers.json`,
in every project:

- **`github`:** [GitHub's MCP server](https://github.com/github/github-mcp-server),
  to read issues, pull requests, code and CI runs with their logs. It's
  read-only, so none of its tools can change anything; Claude Code still has
  `gh` for that. Claude Code signs in with gh's token, which
  `mcp/github-headers.sh` gets each time it connects, so no token is stored.
  Copilot CLI has this server built in.
- **`microsoft-learn`:** [Microsoft's documentation](https://github.com/MicrosoftDocs/mcp),
  current for Azure, .NET and the rest. It needs no sign-in.
- **`context7`:** current documentation for libraries and frameworks, from
  [Context7](https://github.com/upstash/context7). It needs no sign-in, but
  has lower rate limits without an API key.

Each tool's own command adds them: `claude mcp add-json --scope user` and
`copilot mcp add`. A server that's already there under the same name is left
alone, so a machine can keep its own version, such as `context7` with an API
key. To get the shared one back, remove it, with `claude mcp remove <name> -s
user` or `copilot mcp remove <name>`, then rerun `./install.sh`.
`dotfiles doctor` checks both tools have them, and that gh is signed in for
GitHub's server.

If you set `CLAUDE_CONFIG_DIR`, the installer and doctor use that Claude
profile for MCP servers, settings, instructions and skills instead of the
default one. [Omarchy](#omarchy) manages its own accounts: they share settings,
instructions and skills through `~/.claude`, but each has its own MCP servers.

Both tools ask before they use one of these servers' tools, as for their other
tools, unless you've allowed it.

## Skills

`skills/` holds [skills](https://agentskills.io) that Claude Code and GitHub
Copilot CLI share: step-by-step instructions for a task. An agent loads one when
a task calls for it, or when you type `/` and its name. The installer links each
skill into both agents' personal skills folders, `~/.claude/skills` and
`~/.copilot/skills`, so they have it in every project.

| Skill | What it does |
|---|---|
| `pin-github-actions` | pins each action in a repository's workflows to the full commit SHA of its latest release, with the version in a comment |
| [`clean-up-merged-pr`](skills/clean-up-merged-pr/SKILL.md) | checks that the merge kept the changes and no work is left only on this machine, then removes the local branch, unless another session's worktree has it, and the worktree if the agent made it, and updates the base branch. The agent can discard its [entire new worktree folder](skills/clean-up-merged-pr/reference.md#agent-created-worktrees) without asking once the task is complete. Other findings still need an answer before merging or closing. It deletes the remote branch without asking only if it's in the same repo, still points to the PR's head commit and isn't the base or default branch. On macOS it also removes Xcode DerivedData for that worktree only. After you open or merge a PR, it also deletes the local branches your other merged PRs left in that repository on that machine, once their work is merged, and those the default branch already has, asking nothing. Worktrees are left to whoever made them |

- To add a skill, make a folder in `skills/` with a `SKILL.md`, then rerun
  `./install.sh`. Its frontmatter needs a `name`, the same as the folder's, and
  a `description` that says what it does and when to use it.
- A skill that a machine already has under the same name stays in place.
- Once a skill is gone from `skills/`, rerunning the installer removes its links.
- New sessions load new skills. In a running Copilot CLI session, run
  `/skills reload`.

`dotfiles doctor` checks that both agents have each skill.

## Claude Code settings

The installer adds two settings to each machine's `~/.claude/settings.json`,
which Claude Code reads everywhere it runs:

- **A status line,** `claude/statusline.sh`, under the prompt in a terminal:

  ```text
  Opus · dotfiles (main) · 23% context
  ```

  The model, the folder and its git branch, and how much of the context window
  is used. A machine that has a status line of its own keeps it.
- **Notifications,** `claude/notify.sh`, when Claude Code in a terminal needs
  you: to approve something, or because it finished a minute ago. The hook asks
  the terminal to show a desktop notification. Ghostty, iTerm2, WezTerm,
  Windows Terminal (WSL) and kitty show one; other terminals ring the bell.
  Claude Code sends these only to a terminal, so the desktop app and IDEs, which
  notify by themselves, get nothing extra.

Claude Code's settings can't include another file, so the installer merges these
two into `~/.claude/settings.json` with `jq`, and keeps everything else in it.
Settings for one machine, such as permission rules, stay there.

## AI shortcuts

Two shortcuts ask Claude Code for quick help in the shell. Neither runs anything
you haven't seen:

- **Ctrl+X Ctrl+A,** in zsh, PowerShell, and bash on Omarchy: type what you want to do, then
  press it. Claude Code replaces what you typed with a command that does it, for
  you to check and run with Enter:

  ```text
  $ find files over 100 MB changed this week      ← press Ctrl+X Ctrl+A
  $ find . -type f -size +100M -mtime -7
  ```

  It writes for your shell and operating system, and fixes a command you typed
  that doesn't work. From a script or another shell, `ai-command <description>`
  prints the command.
- **`git ai-commit`:** drafts a commit message for the staged changes, in the
  style of the repo's recent commits, and opens your editor with it. Save to
  commit, or delete it all to cancel. It takes `git commit`'s options, such as
  `-s`. For large changes, the draft uses a summary of up to 100 files and the
  first 150,000 bytes of the staged patch. The commit includes all staged changes.

Both use `claude -p` with no tools, so Claude can only answer, not run commands
or read files. The commands use the quick Haiku model and commit messages use
Sonnet. They send only what you typed, or the staged diff and recent commit
subjects. They run in an empty folder with only your user settings, so a repo's
own `CLAUDE.md`, settings and hooks don't apply. Claude Code must be signed in:
`claude auth login`. The installer links both from `~/.local/bin`.

## Worktrees

`wt`, in zsh, and bash on Omarchy, puts each change in its own
[git worktree](https://git-scm.com/docs/git-worktree): a folder with its own
branch. Agents, or you and an agent, can then work on several changes in one
repo at once without touching each other's files.

```bash
wt fix-login   # start a change, and go to its worktree
claude         # or copilot: work on it, and open a pull request
wt             # pick another worktree, with fzf, and go there
wt done        # once the pull request is merged, clean up
```

- **`wt NAME`** makes a branch from the latest default branch on GitHub, in
  `~/.ai-worktrees/REPO-CHECKSUM/NAME` on macOS. The checksum of the main
  checkout's path keeps same-named repositories separate. Elsewhere it uses
  `.claude/worktrees/NAME` in the repo, the same folder Claude Code's own
  `claude --worktree` uses. Existing worktrees are reused wherever they are.
  The branch is named `<your GitHub login>/NAME`, from
  gh's sign-in. To name branches differently, set `git config --global
  wt.branchPrefix`, such as to `me/`, or to `""` for no prefix. If the branch
  already exists, `wt` checks it out there, and if it already has a worktree,
  `wt` goes to it.
- **`wt`** on its own picks a worktree with fzf, and goes there. Tab completes
  the branches that have worktrees.
- **`wt done`**, in a worktree, or `wt done NAME`, cleans up once the pull
  request is merged. First it checks that:
  - the pull request is merged, with gh
  - the branch has no changes or commits that aren't in the pull request
  - the merge changed the same lines as the pull request, which works for a
    squash merge too

  Only then does it remove the worktree and branch, update the default branch,
  and go back to the repo's main folder. If a check fails, it removes nothing,
  and says why. If GitHub still has the branch, it says how to delete it.

A new worktree has only what git tracks, so files that git ignores, such as
`.env`, aren't there. To have `wt` copy them in, list them in a
`.worktreeinclude` file at the top of the repo, as you would for Claude Code's
own worktrees:

```gitignore
# .worktreeinclude: what a new worktree copies from the repo's main folder
.env
.env.local
config/secrets.json
```

It uses the same patterns as `.gitignore`. Only files that git ignores are
copied, so tracked files aren't, and neither are other worktrees. A folder that
git ignores as a whole, such as `node_modules/`, is copied as one. A file that
the worktree's branch tracks stays as the branch has it. Copies are made only
when `wt` makes the worktree, so later changes to them in either folder stay
there.

The global ignore patterns leave `.claude/worktrees/` out of every repo's
changes.

## Homebrew

On macOS, `./install.sh` installs the Homebrew packages in `brew/Brewfile` that
are missing: everyday command-line tools, such as git, gh and Go, and a few
apps, such as Git Credential Manager. Node.js and Python come from mise, as on
other machines: see [Toolchains](#toolchains). It doesn't upgrade the ones already
installed; run `brew upgrade` for that. Without Homebrew it skips this step;
install it from [brew.sh](https://brew.sh) first, or let `bootstrap.sh` do it.

Go Task and Taskwarrior both call their command `task`. When `task` points to
Homebrew's Go Task, the zsh prompt skips the Taskwarrior count so it doesn't
start the build tool in every new terminal.

If a new terminal wouldn't find Homebrew, the installer adds the line that
Homebrew's own installer asks you to add to `~/.zprofile`:
`eval "$(/opt/homebrew/bin/brew shellenv)"`.

It also installs the MesloLGS NF font, which powerlevel10k recommends. The zsh
prompt's segment arrows and git branch icon are Powerline glyphs. Ghostty and
VS Code's terminal draw them themselves, but in Terminal.app they show as `?`
boxes until the profile uses a font that has them. So when you run the installer,
or `dotfiles update`, in Terminal, it changes the font of Terminal's default
profile to MesloLGS NF, at the same size, unless the profile's font has the
glyphs already. It does that only in Terminal, because from another app, macOS
would ask whether that app may control Terminal. To set it yourself instead:
Terminal → Settings → Profiles → your default profile → Text → Font → Change,
and pick MesloLGS NF.

## Environment variables

- `env/env.sh` holds the variables for every machine whose values can be public.
  It has none now, and loads `env.local`.
- `~/.config/dotfiles/env.local` holds the ones for this machine only, and any
  that shouldn't be public, such as Azure subscription IDs or the settings for a
  private Go module proxy (`GOPROXY` and `GONOSUMDB`). It's outside this public
  repo. The installer creates it with those names commented out, readable only
  by you on macOS and Linux.
- Earlier versions set the Go proxy settings on every machine, in `env/env.sh`
  or `~/.profile`. On a machine set up before, the installer adds them to
  `env.local` once, so the machine keeps them. It takes the values from the
  shell that runs `dotfiles update`, or else from the earlier `env/env.sh` in
  this clone's history. Without either, as in a shallow clone, it adds the names
  commented out, with a warning; copy the values from another machine's
  `env.local`. A new machine gets the names commented out.
- It does that once per machine, and records it in
  `~/.config/dotfiles/go-settings-moved`. After that, `env.local` is yours: to
  turn the settings off, comment them out or delete them. Delete that file to
  have the installer look again for the ones that `env.local` has no value for,
  such as after `git fetch --unshallow`; it keeps any that you set or commented
  out. Until a machine has the settings or their names in `env.local`, as after
  a pull without the installer, new shells lack them, and `dotfiles doctor` says
  to run `dotfiles update`.
- Earlier versions also cleared `GOPRIVATE` and `GONOPROXY` at login. Nothing
  does now, so a value that something else sets, such as `/etc/profile` or
  `~/.zshenv`, takes effect, and Go gets the modules it matches directly instead
  of through the proxy. To clear them again on a machine, add
  `export GOPRIVATE=` and `export GONOPROXY=` to its `env.local`. Do that only
  where `GOPROXY` and `GONOSUMDB` cover your private modules, or Go asks its
  public proxy and checksum database about them.
- Lines that earlier installers wrote to `~/.profile`, for the Go proxy settings
  or `AzureSubscriptionId`, move to `env.local`. Their `GOPRIVATE=` and
  `GONOPROXY=` lines are only removed. The file from before is kept as
  `~/.profile.bak`. If `env.local` sets or unsets the name already, the line
  goes in commented out. Otherwise it overrides a line of your own for the same
  name above the one in `~/.profile` that sources `env/env.sh`, as `env/env.sh`
  did in the versions in between; to use yours, move it to the end of
  `env.local`.
- `~/.profile` sources `env/env.sh`, which sources `env.local`, so zsh gets both.
  The PowerShell profile reads both files too.
- Write plain `export NAME=value` lines, without `$variables`, so PowerShell can
  read them.
- A new codespace's `env.local` sets nothing, so set those values as
  [Codespaces secrets](https://docs.github.com/codespaces/managing-your-codespaces/managing-your-account-specific-secrets-for-github-codespaces)
  instead, with access to the repositories that need them. A codespace gets new
  secrets when it restarts.

## Shell tools

| Tool | What it does | Where |
|---|---|---|
| [fzf](https://github.com/junegunn/fzf) | Ctrl-R searches your history, Ctrl-T inserts a file path, and Alt-C changes to a directory, all with fuzzy matching | zsh |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | `z dot` changes to the directory you've used most that matches "dot"; `zi` picks one with fzf | zsh, PowerShell |
| [zsh-autosuggestions](https://github.com/zsh-users/zsh-autosuggestions) | suggests the rest of the command from your history in grey; press → to accept it | zsh |
| [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting) | colors commands as you type, red if they don't exist | zsh |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | `rg login` searches the files in a folder for "login", fast, skipping what `.gitignore` lists | everywhere, agents too |
| [fd](https://github.com/sharkdp/fd) | `fd test` finds files and folders whose names match "test", skipping what `.gitignore` lists | everywhere, agents too |
| [yq](https://github.com/mikefarah/yq) | `yq '.jobs \| keys' ci.yml` reads and edits YAML, as `jq` does JSON | everywhere, agents too |

- The installer downloads the latest fzf and zoxide releases and links them from
  `~/.local/bin`, as it does for delta. Rerunning it updates them. If another
  `fzf` or `zoxide` is already on `PATH`, such as from Homebrew, it uses that one.
- It clones the two zsh plugins into Oh My Zsh's custom plugins folder.
- mise installs the newest ripgrep, fd and yq, from `mise/search-tools.toml`,
  on every machine, dev containers included. Agents, and the commands they run,
  often reach for `rg` and `fd`; Claude Code's own search tool has its own
  ripgrep, but the commands it runs, and Copilot CLI, use what's on `PATH`.
  Rerunning the installer updates them.
- `lib/github-release.sh` has the download code that the delta, fzf, zoxide,
  mise, logfmtpp and gh installers share. When updating these tools, the
  installer checks up to three release tags at a time, then installs each
  tool in order. It doesn't reuse the tags on the next run.
- On Debian and Ubuntu, it adds `skip_global_compinit=1` to `~/.zshenv`, so only
  Oh My Zsh sets up completion. Otherwise `/etc/zsh/zshrc` does it first, which
  slows every new shell, and stops to ask about completion folders that other
  users can write to.

## Toolchains

[mise](https://mise.jdx.dev) gives each project the Node.js, Python or Ruby
version it pins, so you and agents can build and test any repo without setting
it up first. It reads `mise.toml` and `.tool-versions`, and the files other
tools use: `.nvmrc`, `.node-version`, `.python-version`, `.ruby-version` and
`Gemfile`.

```bash
cd some-project
mise install       # installs the versions it pins, if they're missing
node --version     # the pinned version
```

- In zsh and PowerShell, the pinned versions come first on `PATH`, and follow
  you as you `cd`. mise tells you when a project's versions aren't installed.
- Agents don't run your shell's hooks, so they use mise's shims instead:
  small commands, such as `node`, that run the version for the folder they're
  run in. A shell that loads `~/.zshrc` without being interactive, such as the
  one Claude Code saves for its agents, gets the shims first on `PATH`. The
  shared zsh settings skip the prompt, plugins, key bindings and zoxide's
  `z` and `zi` functions in that shell. Scripts can use `zoxide query` directly.
  The shared agent instructions ask agents to run `mise install` in a project
  that pins versions.
- Where nothing is pinned, the default versions run: the newest Node.js,
  Python and uv, from `mise/tools.toml` (on Omarchy, `mise/tools.omarchy.toml`,
  without Python). So `node`, `npx`, `python`, `pip`,
  `uv` and `uvx` work on a new machine, for MCP servers and scripts too.
  Rerunning `./install.sh`, or `dotfiles update`, moves them to the newest
  releases that are past the [release cooldown](#release-cooldown).
- Codespaces and other dev containers don't get the defaults: their own config
  chooses their tools, and a default would override it.
- To pin a version, run `mise use node@22` in a project, which writes its
  `mise.toml`. `mise use --global node@24` overrides the default on this
  machine, in `~/.config/mise/config.toml`.
- mise asks before it uses a project's `mise.toml`, since one can run commands:
  run `mise trust` in a project you trust. Until you do, mise's shims leave it
  out. A new worktree is a new folder, so it needs its own `mise trust`.

The installer downloads the latest mise release and links it from
`~/.local/bin`, as it does for fzf. The shared settings are in
`mise/dotfiles.toml`, the defaults in `mise/tools.toml`, and the search tools
in `mise/search-tools.toml`, which the installer links into
`~/.config/mise/conf.d/`. Settings for one machine go in
`~/.config/mise/config.toml`. Go isn't included: Homebrew installs it on macOS,
and `go` itself downloads the newer version a project's `go.mod` asks for.
Opening zsh or bash doesn't trigger that download. Both shells add the `bin`
directory of the first `GOPATH` entry to `PATH`. If you set `GOPATH`, they
use it without starting Go. Otherwise they ask the installed Go for it.

On Debian and Ubuntu, including WSL and dev containers, the installer uses apt
to install `libatomic1` if it's missing or only partially installed. Node.js's
Linux builds need `libatomic.so.1`, which minimal installations can lack.

Homebrew installed Node.js and Python on Macs set up before this. They stay
installed, but mise's come first on `PATH`; to remove them, run
`brew uninstall node python`, which Homebrew refuses if another package needs
them.

### Release cooldown

mise and npm skip releases less than 3 days old, since hijacked ones are often
found within days. mise's setting is `minimum_release_age` in
`mise/dotfiles.toml`. For npm, `npm/install.sh` adds `min-release-age=3` to
`~/.npmrc`, unless that file already sets `min-release-age` or `before`.

To get a security fix sooner, skip the cooldown for one command:

```bash
mise upgrade --minimum-release-age 0s node
npm install --min-release-age=0 some-package
```

If npm says "No matching version found", "with a date before" and a date, the
cooldown is the reason. Skipping it also skips it for the package's
dependencies.

- mise still installs an exact version, or one in `mise.lock`, however new. npm
  still installs what's in `package-lock.json`, but refuses a new exact version
  that isn't there.
- npm needs version 11.10 or later. Earlier ones, such as the npm that comes
  with Node.js 22, don't apply it, and some warn about an unknown user config.
  Some early npm 11 versions, such as 11.12, fail if a project also sets
  `before`.
- A project's own `.npmrc` can change it or turn it off.
- To change it on one machine, run `mise settings minimum_release_age=7d`, and
  edit `min-release-age` in `~/.npmrc`, which is in days. To turn it off, use
  `0s` for mise and `0` for npm. If you delete the npm line, the installer adds
  it back.
- It doesn't cover Homebrew, the tools the installer downloads from GitHub, such
  as mise itself, or Windows outside WSL.

## Ghostty

On macOS, `brew/Brewfile` installs the [Ghostty](https://ghostty.org) terminal,
unless it's already in `/Applications`. On every machine, the installer links
`ghostty/config.ghostty` to `~/.config/ghostty/config.ghostty`, where Ghostty
reads it, so it's ready whenever Ghostty is installed. The shared config:

- sets up a machine you `ssh` to for Ghostty, so backspace, colors and
  full-screen programs work there
- makes the left Option key Alt on a Mac, whatever the keyboard layout, for
  Claude Code's Option shortcuts and the shell's Alt ones, such as fzf's Alt-C;
  the right Option key still types characters such as é
- brings back windows, tabs and splits after Ghostty quits, on a Mac
- shows a desktop notification when a command that took 15 seconds or more
  finishes in a tab or split you aren't looking at

It keeps Ghostty's own font and theme. Ghostty's font has the symbols the zsh
prompt uses, and Shift+Enter already adds a new line in Claude Code.

Put settings for one machine, such as a theme or font size, in
`~/.config/ghostty/local.ghostty`. Ghostty reads it after the shared config, so
its settings win. If Ghostty already has settings in `config.ghostty` or `config`
in that folder, the installer leaves them in effect and doesn't link the shared
config. To use the shared config, move them to `local.ghostty`, remove the old
file, and rerun `./install.sh`.

## logfmtpp

The installer downloads the latest [logfmtpp](https://github.com/tedchamb/logfmtpp)
release and links it from `~/.local/bin`, as it does for delta, so it needs no
`sudo`. Rerunning it updates it. The releases have builds for Apple silicon Macs
and for Linux on x86-64 and ARM64; on an Intel Mac the installer skips
`logfmtpp`.

If another `logfmtpp` is already on `PATH`, such as your own build, the
installer leaves it in place. The `/usr/local/bin` link that earlier versions
made points to the installer's own copy, so that copy still gets updated.

## Git

`~/.gitconfig` stays a regular file on each machine. The installer adds an
`[include]` of `git/gitconfig.symlink` at its top, so:

- Shared settings go in `git/gitconfig.symlink`.
- Settings for one machine, such as credential helpers, go in `~/.gitconfig`
  and override the shared ones. Tools that run `git config --global` write
  there too, so they never change this repo.

The global ignore patterns are in `git/gitignore.symlink`, linked to
`~/.gitignore`.

### Shared defaults

`git/gitconfig.symlink` also sets defaults that every machine gets. To change one
on a machine, set it in `~/.gitconfig`.

- `push.autoSetupRemote`: `git push` on a new branch works without
  `--set-upstream`.
- `fetch.prune`: fetching drops remote-tracking branches that were deleted on
  the remote.
- `merge.conflictStyle = zdiff3`: conflict markers also show the original text.
- `rerere.enabled`: git remembers how you resolved a conflict and reuses it.
- `rebase.autoSquash` and `rebase.autoStash`: rebasing applies `fixup!` commits
  and stashes uncommitted changes.
- `diff.algorithm = histogram` and `diff.colorMoved`: clearer diffs, with moved
  lines in their own colors.
- `branch.sort = -committerdate` and `tag.sort = version:refname`: branches with
  the newest commits first, and tags in version order.
- `init.defaultBranch = main`.

### Commit signing

The installer signs commits and tags with your SSH key (`~/.ssh/id_ed25519.pub`,
or else `id_ecdsa` or `id_rsa`), so GitHub shows them as Verified.

- It sets this up in `~/.gitconfig`, for each machine, and only if `~/.gitconfig`
  doesn't set `user.signingkey` or `commit.gpgsign` already. To keep a machine
  from signing, set `commit.gpgsign = false` there.
- It skips codespaces, where GitHub signs commits itself.
- It writes `~/.config/git/allowed_signers`, so `git log --show-signature`
  can check the signatures.
- GitHub shows the commits as Verified once you add the key there as a
  signing key, once per key:

  ```bash
  gh auth refresh -h github.com -s admin:ssh_signing_key
  gh ssh-key add ~/.ssh/id_ed25519.pub --type signing --title "$(hostname -s)"
  ```

### Push guard

Before each push, git runs `git/push-guard`. It stops a push to a public
repository on github.com when the commits being pushed have a value from
`~/.config/dotfiles/private-values`, such as your work email address, a tenant
ID or an internal hostname. This keeps them out of public repos, whether you or
an agent pushes.

- List the values in `~/.config/dotfiles/private-values`, one per line. The
  installer creates the file with only comments, readable only by you, and it
  never goes in this repo.
- It looks in the lines the commits add, their file names and their messages,
  ignoring case. It never prints the values: it says which commit, file and
  line has one, and which line of the list.
- It doesn't check who wrote the commits: the email on them comes from
  `user.email` in your git config.
- It checks only commits the remote doesn't have yet, and leaves out commits
  that another public GitHub repo already has, such as the upstream of a fork.
- It asks GitHub whether the repo is public only when it finds a value, so most
  pushes need no network. If GitHub doesn't answer, it stops the push.
- If the values are fine to publish, push with:

  ```bash
  git -c hook.dotfiles-push-guard.enabled=false push
  ```

The installer sets it up in `~/.gitconfig`, as a hook that runs alongside each
repo's own `pre-push` hook. That needs git 2.54 or later: older versions skip
it, and the doctor warns. On macOS, the Brewfile installs a current git.

### delta

Diffs in `git diff`, `log -p`, `show` and `add -p` go through
[delta](https://github.com/dandavison/delta), with syntax highlighting and line
numbers. Press `n` and `N` to jump between files.

- The installer downloads delta's latest release and links it from
  `~/.local/bin`, so it needs no `sudo`. If another `delta` is already on `PATH`,
  such as one from Homebrew, it uses that one.
- Without delta, git pages through `$PAGER` or `less` as before.
- To show diffs side by side on a machine, add
  `export DELTA_FEATURES='+side-by-side'` to `~/.config/dotfiles/env.local`.

Machines set up before this used a symlink for `~/.gitconfig`. Rerunning
`./install.sh` replaces it. If tools had written settings into
`git/gitconfig.symlink`, the installer warns: move those settings to
`~/.gitconfig`, then discard the change in this repo.

## Instructions for AI agents

`claude/CLAUDE.md` holds the instructions Claude Code and GitHub Copilot CLI
follow in every project: how to handle pull requests, how to clean up after a
merge, how to test, and what to keep out of public repos.

Agents [coordinate parallel work](claude/CLAUDE.md#coordinating-parallel-work)
where edits overlap, keep feature docs with the change and resolve conflicts
before review. In every repository, agents merge PRs they're responsible for
once the [merge conditions](claude/CLAUDE.md#after-review) pass. Drafts, holds,
review-only requests and stricter repository rules still apply.

Agents [ask before running code from other authors' PRs](claude/CLAUDE.md#running-code-from-other-authors-prs),
even in a container or VM. Without approval they can still review the
diff and existing check results as text.

Each [required PR review](claude/CLAUDE.md#independent-pr-reviews) needs its
own independent expert agent. Use the full diff at the PR's current head to
decide which reviews apply:

| Review | When required |
| --- | --- |
| Security | Every PR, including documentation-only PRs |
| Performance | Every PR unless it changes only documentation |
| Correctness and engineering quality | Every PR unless it changes only documentation |
| Product and UX | User-facing changes |
| Compatibility and data integrity | Changes to storage, APIs, migrations or configuration |
| Accessibility | Only when the repository's instructions opt in |

Post the reviewed commit SHA and each verdict on the PR. For each new head,
reassess the full diff, repeat the required reviews and post the new SHA and
verdicts. Don't merge if a required agent is unavailable, a required review
is missing or stale, or a blocking finding remains unresolved. Advisory
suggestions don't block a merge. These are instructions for the agents, not
GitHub branch protection rules.

Agents [act on review findings](claude/CLAUDE.md#acting-on-review-findings)
without asking which to fix. They fix blockers in the PR and include advisory
fixes when that's more efficient. With no blockers, they merge when ready
instead of changing the reviewed head for advisories alone. For deferred
work worth doing on its own, they link an existing issue or open one and
prioritize it by user impact alongside the backlog. They explain declined
suggestions in the PR review summary without filing issues.

While an agent is running, it [retries interrupted reviews](claude/CLAUDE.md#recovering-interrupted-reviews)
after waits of 1, 3, 5 and 10 minutes. It keeps completed reviews for the
same commit and stops for billing, quota or authentication problems.
This doesn't schedule a job or restart a stopped agent.

When findings pile up, the agent [decides whether to split the PR](claude/CLAUDE.md#when-reviews-keep-finding-problems)
and follows through. It fixes related problems together or opens smaller
PRs if that saves work. Each replacement needs its own tests and reviews.
Neither recovery nor splitting grants permission to merge.

Claude Code reads `~/.claude/CLAUDE.md` in every project. The installer keeps
that a regular file on each machine, and adds this line at its top:

```text
@/path/to/dotfiles/claude/CLAUDE.md
```

Claude Code loads the imported file with it, so:

- Shared instructions go in `claude/CLAUDE.md`.
- Instructions for one machine go below that line in `~/.claude/CLAUDE.md`, and
  stay out of this public repo. So does anything Claude Code writes there when
  asked to.

To see the files Claude Code loaded, run `/context all` in a session and look
under Memory files.

GitHub Copilot CLI follows the same instructions. It reads
`~/.copilot/instructions/*.instructions.md` in every project, and the installer
links `~/.copilot/instructions/dotfiles.instructions.md` to `claude/CLAUDE.md`.
Instructions for one machine go in `~/.copilot/copilot-instructions.md`.
