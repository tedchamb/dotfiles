[![test-install](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml/badge.svg)](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml)

# dotfiles

Run `./install.sh` to install the dotfiles.

If PowerShell (`pwsh`) is not installed, the installer skips the PowerShell
profile and `logfmtpp` setup, whose release downloader requires PowerShell.
Other setup steps, including VS Code extensions, still run. Install PowerShell
and rerun `./install.sh` to enable the skipped steps.

## Git

`~/.gitconfig` stays a regular file on each machine. The installer adds an
`[include]` of `git/gitconfig.symlink` at its top, so:

- Shared settings go in `git/gitconfig.symlink`.
- Settings for one machine, such as credential helpers, go in `~/.gitconfig`
  and override the shared ones. Tools that run `git config --global` write
  there too, so they never change this repo.

The global ignore patterns are in `git/gitignore.symlink`, linked to
`~/.gitignore`.

Machines set up before this used a symlink for `~/.gitconfig`. Rerunning
`./install.sh` replaces it. If tools had written settings into
`git/gitconfig.symlink`, the installer warns: move those settings to
`~/.gitconfig`, then discard the change in this repo.
