[![test-install](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml/badge.svg)](https://github.com/tedchamb/dotfiles/actions/workflows/test-install.yml)

# dotfiles

Run `./install.sh` to install the dotfiles.

If PowerShell (`pwsh`) is not installed, the installer skips the PowerShell
profile; the other steps still run. Install PowerShell and rerun `./install.sh`
to add it.

## Environment variables

- `env/env.sh` holds the variables for every machine, such as the Go proxy
  settings.
- `~/.config/dotfiles/env.local` holds the ones for this machine only, such as
  Azure subscription IDs. It's outside this public repo, and the installer
  creates it with the variable names commented out.
- `~/.profile` sources `env/env.sh`, which sources `env.local`, so zsh gets both.
  The PowerShell profile reads both files too.
- Write plain `export NAME=value` lines, without `$variables`, so PowerShell can
  read them.
- New codespaces start without `env.local`, so set those values as
  [Codespaces secrets](https://docs.github.com/codespaces/managing-your-codespaces/managing-your-account-specific-secrets-for-github-codespaces)
  instead.

## logfmtpp

`logfmtpp` releases only include a Linux x86-64 build. On other platforms, such
as macOS, the installer builds the release from source, which needs Go and git;
without them it skips `logfmtpp`.

The installer links `logfmtpp` from `~/.local/bin`, so it needs no `sudo`, and
zsh and PowerShell add that folder to the end of `PATH`. If another `logfmtpp`
is already on `PATH`, such as your own build or the `/usr/local/bin` link that
earlier versions made, the installer leaves it in place.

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
