#!/usr/bin/env bash

# Checks this machine's dotfiles setup, and says how to fix what's wrong. Run it as
# `dotfiles doctor` in zsh, bash or PowerShell, or as ./doctor.sh. It changes nothing, and
# exits with an error if it finds a problem; warnings alone don't fail it.

set -u

if [[ $# -gt 0 ]]; then
  sed -n '3,5p' "$0" | sed -E 's/^# ?//'
  if [[ "$1" == -h || "$1" == --help ]]; then exit 0; fi
  exit 2
fi

repo=$(cd "$(dirname "$0")" && pwd -P)
tempDir=$(mktemp -d)
trap 'rm -rf "$tempDir"' EXIT
reinstall="run: cd '$repo' && ./install.sh"

if [[ -t 1 ]]; then
  green=$'\e[32m' yellow=$'\e[33m' red=$'\e[31m' bold=$'\e[1m' reset=$'\e[0m'
else
  green='' yellow='' red='' bold='' reset=''
fi
problems=0
warnings=0

section() { printf '\n%s%s%s\n' "$bold" "$1" "$reset"; }
ok() { printf '  %s✓%s %s\n' "$green" "$reset" "$1"; }
# warn and problem take a message, and optionally how to fix it.
warn() {
  warnings=$((warnings + 1))
  printf '  %s!%s %s\n' "$yellow" "$reset" "$1"
  if [[ -n "${2:-}" ]]; then printf '    → %s\n' "$2"; fi
}
problem() {
  problems=$((problems + 1))
  printf '  %s✗%s %s\n' "$red" "$reset" "$1"
  if [[ -n "${2:-}" ]]; then printf '    → %s\n' "$2"; fi
}
plural() { if [[ "$1" == 1 ]]; then printf '%s %s' "$1" "$2"; else printf '%s %ss' "$1" "$2"; fi; }

# Variables that env/env.sh or this machine's env.local sets; the zsh or bash and PowerShell
# checks compare them.
envShared="$repo/env/env.sh"
envLocal="$HOME/.config/dotfiles/env.local"
# env.local's own names, for the count in the Environment variables section. These read it in
# the C locale, since macOS's awk stops at a byte that isn't valid UTF-8 in a UTF-8 one.
envLocalNames=''
if [[ -r "$envLocal" ]]; then
  envLocalNames=$(LC_ALL=C sed -nE 's/^[[:space:]]*export[[:space:]]+([A-Za-z_][A-Za-z0-9_]*)=.*/\1/p' "$envLocal" | sort -u)
fi
envFiles=("$envShared")
if [[ -r "$envLocal" ]]; then envFiles+=("$envLocal"); fi
# Keep the last export per name, without the enclosing quotes, as the PowerShell profile does.
# Both shells read env.local after env/env.sh, so its value wins.
envValues=$(LC_ALL=C awk '
  /^[[:space:]]*export[[:space:]]+[A-Za-z_][A-Za-z0-9_]*=/ {
    sub(/^[[:space:]]*export[[:space:]]+/, "")
    name = substr($0, 1, index($0, "=") - 1)
    value = substr($0, length(name) + 2)
    sub(/[[:space:]]+$/, "", value)
    if (value ~ /^\047.*\047$/) value = substr(value, 2, length(value) - 2)
    if (value ~ /^".*"$/) value = substr(value, 2, length(value) - 2)
    values[name] = value
  }
  END { for (name in values) print name "=" values[name] }
' "${envFiles[@]}") || {
  problem "Couldn't read exports from env/env.sh and env.local" "check $envShared and $envLocal"
  exit 1
}
if ! envValues=$(printf '%s\n' "$envValues" | LC_ALL=C sort -t '=' -k1,1) ||
  ! envNames=$(printf '%s\n' "$envValues" | LC_ALL=C cut -d '=' -f1); then
  problem "Couldn't list exports from env/env.sh and env.local" "check the sort and cut commands"
  exit 1
fi
# Compare complete records as strings (including any extra equals signs), reporting names only.
missingEnvNames() {
  [[ -n "$envNames" ]] || return 0
  printf '%s\n' "$1" | LC_ALL=C awk -F= '
    FILENAME == "-" {
      if ($1 ~ /^env\./) actual[substr($1, 5)] = substr($0, 5)
      next
    }
    actual[$1] != $0 { printf " %s", $1 }
  ' - <(printf '%s\n' "$envValues")
}

# The shell new terminals start: zsh, or bash on Omarchy, which keeps its own bash setup.
# shellcheck source=lib/claude-homes.sh
source "$repo/lib/claude-homes.sh"
shellName=zsh
if isOmarchy; then shellName=bash; fi

# Start a new interactive zsh, as a new terminal tab does, and have it report what it loaded.
# It writes the report to a file: Oh My Zsh prints window titles to stdout before each command.
{
  echo '{'
  cat <<'EOF'
print -r -- "z=${+functions[z]}"
print -r -- "localBin=${path[(Ie)$HOME/.local/bin]}"
print -r -- "mise=${MISE_SHELL-}"
print -r -- "promptMode=$POWERLEVEL9K_MODE"
for tool in delta fzf zoxide mise logfmtpp claude copilot gh; do print -r -- "tool.$tool=$(whence -p $tool)"; done
EOF
  for name in $envNames; do printf "print -r -- \"env.%s=\${%s-}\"\n" "$name" "$name"; done
  printf '} > %q\n' "$tempDir/zsh.out"
} > "$tempDir/probe.zsh"
# The same for bash, which reads ~/.bashrc as an interactive shell.
{
  echo '{'
  cat <<'EOF'
printf '%s\n' "z=$(declare -F z > /dev/null && echo 1 || echo 0)"
printf '%s\n' "dotfiles=$(declare -F dotfiles > /dev/null && echo 1 || echo 0)"
printf '%s\n' "gaWt=$(declare -f ga 2> /dev/null | grep -qw wt && echo 1 || echo 0)"
case ":$PATH:" in *":$HOME/.local/bin:"*) echo localBin=1 ;; *) echo localBin=0 ;; esac
printf '%s\n' "mise=${MISE_SHELL-}"
for tool in delta fzf zoxide mise logfmtpp claude copilot gh; do printf '%s\n' "tool.$tool=$(type -P "$tool")"; done
EOF
  for name in $envNames; do printf "printf '%%s\\\\n' \"env.%s=\${%s-}\"\n" "$name" "$name"; done
  printf '} > %q\n' "$tempDir/bash.out"
} > "$tempDir/probe.bash"
shellProbe=''
if [[ "$shellName" == zsh ]] && command -v zsh > /dev/null; then
  (cd "$HOME" && DISABLE_AUTO_UPDATE=true POWERLEVEL9K_DISABLE_GITSTATUS=true \
    zsh -i -o sourcetrace "$tempDir/probe.zsh" < /dev/null > /dev/null 2> "$tempDir/zsh.err")
  shellProbe=$(cat "$tempDir/zsh.out" 2> /dev/null)
elif [[ "$shellName" == bash ]]; then
  (cd "$HOME" && bash -i "$tempDir/probe.bash" < /dev/null > /dev/null 2> "$tempDir/bash.err")
  shellProbe=$(cat "$tempDir/bash.out" 2> /dev/null)
fi
shellValue() { printf '%s\n' "$shellProbe" | sed -n "s/^$1=//p" | tail -n 1; }
sourced() { grep -c "$1:1> <sourcetrace>" "$tempDir/zsh.err"; }

section "Repo: $repo"
branch=$(git -C "$repo" symbolic-ref -q --short HEAD)
if [[ -n "$branch" && "$branch" != main ]]; then
  warn "on branch $branch, not main" "run: git -C '$repo' switch main"
elif [[ -n "$branch" ]]; then
  behind=$(git -C "$repo" rev-list --count HEAD..origin/main 2> /dev/null || echo 0)
  if [[ "$behind" -gt 0 ]]; then
    warn "on main, $(plural "$behind" commit) behind origin/main as of the last fetch" "run: dotfiles update"
  else
    ok "on main, up to date with origin/main as of the last fetch"
  fi
fi
changes=$(git -C "$repo" status --porcelain | wc -l | tr -d ' ')
if [[ "$changes" -gt 0 ]]; then
  warn "$(plural "$changes" "uncommitted change")" "see: git -C '$repo' status"
else
  ok "no uncommitted changes"
fi
# install.sh adds this line once per checkout it runs from; the last one is in effect.
profileRepo=$(sed -n 's/^export DOTFILESPATH=//p' "$HOME/.profile" 2> /dev/null | tail -n 1)
if [[ "$profileRepo" == "$repo" ]]; then
  ok "set as DOTFILESPATH in ~/.profile"
elif [[ -n "$profileRepo" ]]; then
  # Every other check would compare this machine to the wrong checkout.
  problem "this machine is set up from $profileRepo, not from this checkout" "run: '$profileRepo/doctor.sh'"
  printf '\n%s\n' "$(plural "$problems" problem), $(plural "$warnings" warning)"
  exit 1
else
  problem "not set as DOTFILESPATH in ~/.profile" "$reinstall"
fi

section "Git"
# Read settings as git does outside any repo: system, then ~/.gitconfig and what it includes.
git init -q "$tempDir/no-repo"
gitConfig() { git -C "$tempDir/no-repo" config "$@"; }
sharedGitconfig="$repo/git/gitconfig.symlink"
if [[ -L "$HOME/.gitconfig" ]]; then
  problem "Your ~/.gitconfig is a symlink, so tools that run git config --global change this repo" "$reinstall"
elif [[ ! -f "$HOME/.gitconfig" ]]; then
  problem "No ~/.gitconfig" "$reinstall"
else
  includes=$(git config --file "$HOME/.gitconfig" --get-all include.path | grep -cxF "$sharedGitconfig")
  if [[ "$includes" == 1 ]]; then
    ok "Your ~/.gitconfig includes git/gitconfig.symlink"
  elif [[ "$includes" == 0 ]]; then
    problem "Your ~/.gitconfig doesn't include git/gitconfig.symlink" "$reinstall"
  else
    warn "Your ~/.gitconfig includes git/gitconfig.symlink $includes times" "remove the extra [include] sections from ~/.gitconfig"
  fi
fi
if [[ -n "$(git -C "$repo" status --porcelain -- git/gitconfig.symlink)" ]]; then
  warn "git/gitconfig.symlink has uncommitted changes, maybe written by a tool" "move settings for this machine to ~/.gitconfig, then run: git -C '$repo' checkout -- git/gitconfig.symlink"
fi
if [[ "$(gitConfig push.autoSetupRemote)" == true ]]; then
  ok "the shared defaults are in effect"
else
  problem "the shared defaults aren't in effect" "$reinstall"
fi
touch "$tempDir/no-repo/.DS_Store"
if git -C "$tempDir/no-repo" check-ignore -q .DS_Store; then
  ok "the global ignore patterns (git/gitignore.symlink) are in effect"
else
  problem "git doesn't ignore .DS_Store, so the global ignore patterns aren't in effect" "$reinstall"
fi
xdgIgnore="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
if [[ -s "$xdgIgnore" ]]; then
  warn "git doesn't read $xdgIgnore, because core.excludesfile points to ~/.gitignore" "move its patterns to git/gitignore.symlink, then delete it"
fi
if [[ -n "${GIT_PAGER:-}" ]]; then
  warn "GIT_PAGER is set to '$GIT_PAGER', so git doesn't page through delta" "unset GIT_PAGER"
elif [[ "$(gitConfig core.pager)" == *delta* ]]; then
  ok "git pages diffs through delta"
else
  warn "core.pager is set to '$(gitConfig core.pager)' instead of delta" "remove core.pager from ~/.gitconfig"
fi
if [[ "$(gitConfig --bool filter.lfs.required)" == true ]] && ! command -v git-lfs > /dev/null; then
  problem "git-lfs isn't installed, but the shared settings require its filter, so cloning a repo that uses Git LFS fails" "$reinstall"
fi
# Credential helpers from every scope, in order. An empty value clears the ones before it.
helpers=$(gitConfig --get-all credential.helper | awk 'NF == 0 { list = ""; next } { list = list $0 "\n" } END { printf "%s", list }')
gcm=$(command -v git-credential-manager || true)
if [[ -z "$gcm" && -x /usr/local/share/gcm-core/git-credential-manager ]]; then
  gcm=/usr/local/share/gcm-core/git-credential-manager
fi
if [[ -n "$gcm" && "$helpers" != *manager* ]]; then
  warn "Git Credential Manager is installed, but git uses ${helpers:-no credential helper}" "run: git config --global credential.helper '' && git config --global --add credential.helper '$gcm'"
elif [[ -z "$helpers" ]]; then
  warn "git has no credential helper, so it asks for passwords"
else
  ok "credential helper: $(printf '%s\n' "$helpers" | tail -n 1)"
fi
# Commit signing, which git/install.zsh sets up with an SSH key. A codespace signs commits itself.
if [[ "${CODESPACES:-}" != true ]]; then
  signingKey=$(gitConfig user.signingkey)
  signingKeyFile=${signingKey/#\~/$HOME}
  signingKeyFile=${signingKeyFile%.pub}
  if [[ "$(gitConfig --bool commit.gpgsign)" != true ]]; then
    if [[ "$(git config --file "$HOME/.gitconfig" --bool commit.gpgsign)" == false ]]; then
      ok "commit signing is turned off in ~/.gitconfig"
    elif compgen -G "$HOME/.ssh/id_*.pub" > /dev/null; then
      warn "commits aren't signed" "$reinstall"
    else
      warn "commits aren't signed, and there's no SSH key in ~/.ssh to sign them with" "run: ssh-keygen -t ed25519, then $reinstall"
    fi
  elif [[ "$(gitConfig gpg.format)" != ssh ]]; then
    ok "commits are signed with $(gitConfig gpg.format || echo GPG)"
  elif [[ -z "$signingKey" ]]; then
    problem "commit signing is on, but user.signingkey isn't set, so commits fail" "run: git config --global user.signingkey ~/.ssh/id_ed25519.pub"
  elif [[ "$signingKey" == ssh-* || "$signingKey" == key::* ]]; then
    ok "commits are signed with the SSH key in user.signingkey"
  elif [[ ! -r "$signingKeyFile.pub" ]]; then
    problem "commit signing is on, but its key $signingKey doesn't exist, so commits fail" "set user.signingkey in ~/.gitconfig to your SSH public key"
  elif ssh-add -L 2> /dev/null | grep -qF "$(cut -d ' ' -f 2 "$signingKeyFile.pub")" ||
    ssh-keygen -y -P '' -f "$signingKeyFile" > /dev/null 2>&1; then
    ok "commits are signed with $signingKey"
  else
    # The key has a passphrase. git signs with ssh-keygen, which uses the key from the SSH agent,
    # and asks for the passphrase when the agent doesn't have it.
    if [[ "$(uname -s)" == Darwin ]]; then addKey="ssh-add --apple-use-keychain"; else addKey="ssh-add"; fi
    warn "commits are signed with $signingKey, but the SSH agent doesn't have it, so each commit asks for its passphrase" "run: $addKey '$signingKeyFile'"
  fi
fi
# The push guard, git/push-guard, which git/install.zsh sets up as a hook in ~/.gitconfig
privateValues="$HOME/.config/dotfiles/private-values"
gitVersion=$(git version | awk '{ print $3 }')
gitMajor=${gitVersion%%.*}
gitMinor=${gitVersion#*.}
gitMinor=${gitMinor%%.*}
if [[ "$(gitConfig --get hook.dotfiles-push-guard.command)" != "$repo/git/push-guard" ]] ||
  ! gitConfig --get-all hook.dotfiles-push-guard.event | grep -qx pre-push; then
  problem "git doesn't run the push guard, git/push-guard, before each push" "$reinstall"
elif [[ "$gitMajor" -lt 2 || ("$gitMajor" == 2 && "$gitMinor" -lt 54) ]]; then
  if [[ "$(uname -s)" == Darwin ]]; then
    gitFix="run: brew upgrade git"
  else
    gitFix="install git 2.54 or later, such as from the git-core PPA on Ubuntu"
  fi
  warn "git $gitVersion skips hooks set in git config, so it doesn't run the push guard" "$gitFix"
elif [[ "$(gitConfig --bool hook.dotfiles-push-guard.enabled)" == false ]]; then
  warn "the push guard is turned off: hook.dotfiles-push-guard.enabled is false" "remove that setting from your git config"
elif [[ ! -f "$privateValues" ]]; then
  warn "the push guard has no ~/.config/dotfiles/private-values to look for" "$reinstall, then add values to it"
else
  valueCount=$(grep -c -v -E '^[[:space:]]*(#|$)' "$privateValues")
  if [[ "$valueCount" == 0 ]]; then
    warn "the push guard has no values to look for" "add your work email addresses, tenant IDs and internal hostnames to ~/.config/dotfiles/private-values, one per line"
  else
    ok "the push guard looks for $(plural "$valueCount" value) from ~/.config/dotfiles/private-values in pushes to public GitHub repositories"
  fi
fi

if [[ "$shellName" == bash ]]; then
section "bash"
loginShell=$(getent passwd "${USER:-$(id -un)}" 2> /dev/null | cut -d: -f7)
loginShell=${loginShell:-${SHELL:-}}
if [[ "$loginShell" == */bash ]]; then
  ok "bash is your login shell, as Omarchy's setup expects"
else
  warn "Your login shell is ${loginShell:-unknown}, not bash, so Omarchy's shell setup doesn't load" "run: chsh -s /bin/bash"
fi
bashrcLoads=$(grep -cxF "source '$repo/bash/dotfiles.bash'" "$HOME/.bashrc" 2> /dev/null)
if [[ "$bashrcLoads" == 1 ]]; then
  ok "Your ~/.bashrc sources bash/dotfiles.bash"
elif [[ "${bashrcLoads:-0}" == 0 ]]; then
  problem "Your ~/.bashrc doesn't source bash/dotfiles.bash" "$reinstall"
else
  warn "Your ~/.bashrc sources bash/dotfiles.bash $bashrcLoads times" "remove the extra source lines from ~/.bashrc"
fi
if [[ -z "$shellProbe" ]]; then
  problem "a new bash didn't start" "$reinstall"
else
  if [[ "$(shellValue dotfiles)" == 1 ]]; then
    ok "a new bash has the dotfiles command"
  else
    problem "a new bash doesn't have the dotfiles command" "$reinstall"
  fi
  if [[ "$(shellValue gaWt)" == 1 ]]; then
    ok "Omarchy's ga and gd use wt, so there's one kind of worktree"
  else
    warn "Omarchy's ga and gd make worktrees of their own kind, beside the repo, instead of using wt" "$reinstall"
  fi
  if [[ "$(shellValue z)" == 1 ]]; then
    ok "it has zoxide's z"
  else
    problem "it doesn't have zoxide's z" "$reinstall"
  fi
  # A shell without a terminal, like this one, always says it has no job control.
  bashErrors=$(sed $'s/\x1b\\[[0-9;]*m//g' "$tempDir/bash.err" |
    grep -vE 'cannot set terminal process group|no job control in this shell|^[[:space:]]*$' |
    sed 's/^/      /' | head -n 5)
  if [[ -n "$bashErrors" ]]; then
    problem "it printed errors as it started:"$'\n'"$bashErrors" "to see them all, run: bash -i -c exit"
  else
    ok "it starts without errors"
  fi
fi
else
  section "zsh"
  if [[ "$(uname -s)" != Darwin ]]; then
    loginShell=$(getent passwd "${USER:-$(id -un)}" 2> /dev/null | cut -d: -f7)
    loginShell=${loginShell:-${SHELL:-}}
    if [[ "$loginShell" == */zsh ]]; then
      ok "zsh is your login shell"
    else
      warn "Your login shell is ${loginShell:-unknown}, not zsh" "run: chsh -s \"\$(command -v zsh)\""
    fi
  fi
  if [[ -L "$HOME/.zshrc" ]]; then
    problem "Your ~/.zshrc is a symlink, so installers that add to it change this repo" "$reinstall"
  else
    zshrcLoads=$(grep -cxF "source '$repo/zsh/zshrc.symlink'" "$HOME/.zshrc" 2> /dev/null)
    if [[ "$zshrcLoads" == 1 ]]; then
      ok "Your ~/.zshrc sources zsh/zshrc.symlink"
    elif [[ "${zshrcLoads:-0}" == 0 ]]; then
      problem "Your ~/.zshrc doesn't source zsh/zshrc.symlink" "$reinstall"
    else
      warn "Your ~/.zshrc sources zsh/zshrc.symlink $zshrcLoads times" "remove the extra source lines from ~/.zshrc"
    fi
  fi
  if [[ -n "$(git -C "$repo" status --porcelain -- zsh/zshrc.symlink)" ]]; then
    warn "zsh/zshrc.symlink has uncommitted changes, maybe written by an installer" "move settings for this machine to ~/.zshrc, then run: git -C '$repo' checkout -- zsh/zshrc.symlink"
  fi
  if [[ "$(readlink "$HOME/.p10k.zsh")" == "$repo/p10k/p10k.zsh.symlink" ]]; then
    ok "Your ~/.p10k.zsh links to p10k/p10k.zsh.symlink"
  else
    problem "Your ~/.p10k.zsh doesn't link to p10k/p10k.zsh.symlink" "$reinstall"
  fi
  if [[ -z "$shellProbe" ]]; then
    problem "a new zsh didn't start, or isn't installed" "$reinstall"
  else
    ohMyZshLoads=$(sourced /oh-my-zsh.sh)
    if [[ "$ohMyZshLoads" == 1 ]]; then
      ok "a new zsh loads Oh My Zsh once"
    else
      problem "a new zsh loads Oh My Zsh $ohMyZshLoads times" "$reinstall"
    fi
    if [[ "$(shellValue promptMode)" == powerline ]]; then
      ok "it loads the prompt settings"
    else
      problem "it doesn't load the prompt settings from ~/.p10k.zsh" "$reinstall"
    fi
    for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
      loads=$(sourced "/$plugin.zsh")
      if [[ "$loads" == 1 ]]; then
        ok "it loads $plugin"
      elif [[ "$loads" == 0 ]]; then
        problem "it doesn't load $plugin" "$reinstall"
      else
        problem "it loads $plugin $loads times" "$reinstall"
      fi
    done
    if [[ "$(shellValue z)" == 1 ]]; then
      ok "it has zoxide's z"
    else
      problem "it doesn't have zoxide's z" "$reinstall"
    fi
    # Shells without a terminal, like this one, always print gitstatus and job control errors.
    # An error that doesn't name its file, as "file:line: message" does, is shown with the
    # file zsh started loading last, as sourcetrace reports it.
    zshErrors=$(sed $'s/\x1b\\[[0-9;]*m//g' "$tempDir/zsh.err" | awk '
      / <sourcetrace>$/ { file = $0; sub(/^\+/, "", file); sub(/:[0-9]+> <sourcetrace>$/, "", file); next }
      /^\+|^[[:space:]]*$|gitstatus|GITSTATUS_LOG_LEVEL|extra diagnostics on error|^[[:space:]]*exec zsh[[:space:]]*$|can.t change option: monitor/ { next }
      /^[^ ]*:[0-9]+: / || file == "" { print "      " $0; next }
      { printf "      %s (after zsh loaded %s)\n", $0, file }' | head -n 5)
    if [[ -n "$zshErrors" ]]; then
      problem "it printed errors as it started:"$'\n'"$zshErrors" "to see them all, run: zsh -i -c exit"
    else
      ok "it starts without errors"
    fi
  fi

fi

section "Tools"
if [[ -n "$shellProbe" ]]; then
  if [[ "$(shellValue localBin)" -gt 0 ]]; then
    ok "$shellName has ~/.local/bin on PATH"
  else
    problem "$shellName doesn't add ~/.local/bin to PATH" "$reinstall"
  fi
  # gh comes from gh/install.sh on Linux, and from brew/Brewfile on macOS.
  for tool in delta fzf zoxide mise gh; do
    toolPath=$(shellValue "tool.$tool")
    if [[ -z "$toolPath" ]]; then
      problem "$tool isn't on PATH in $shellName" "$reinstall"
    elif ! version=$("$toolPath" --version < /dev/null 2> /dev/null | head -n 1) || [[ -z "$version" ]]; then
      problem "$tool at $toolPath doesn't run" "$reinstall"
    else
      ok "$tool: $toolPath ($version)"
    fi
  done
  # mise/install.sh installs mise, and zsh/zshrc.symlink, or Omarchy's bash setup, activates it.
  if [[ -n "$(shellValue tool.mise)" ]]; then
    if [[ -n "$(shellValue mise)" ]]; then
      ok "$shellName activates mise, so a project's pinned Node.js, Python and Ruby come first on PATH"
    else
      problem "$shellName doesn't activate mise" "$reinstall"
    fi
  fi
  fzfPath=$(shellValue tool.fzf)
  if [[ "$shellName" == zsh && -n "$fzfPath" ]] && ! "$fzfPath" --zsh < /dev/null > /dev/null 2>&1; then
    warn "fzf at $fzfPath is older than 0.48, so zsh skips its key bindings" "remove it, then $reinstall"
  fi
  logfmtppPath=$(shellValue tool.logfmtpp)
  if [[ -z "$logfmtppPath" && "$(uname -s)/$(uname -m)" == Darwin/x86_64 ]]; then
    warn "logfmtpp isn't on PATH in $shellName; its releases have no build for Intel Macs"
  elif [[ -z "$logfmtppPath" ]]; then
    problem "logfmtpp isn't on PATH in $shellName" "$reinstall"
  elif [[ "$(printf 'msg=doctor\n' | "$logfmtppPath" 2> /dev/null)" != *doctor* ]]; then
    problem "logfmtpp at $logfmtppPath doesn't run" "$reinstall"
  else
    ok "logfmtpp: $logfmtppPath"
  fi
fi
# mise/install.sh links the shared mise settings into mise's global config.
miseSettings="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/dotfiles.toml"
if [[ "$miseSettings" -ef "$repo/mise/dotfiles.toml" ]]; then
  ok "mise uses the shared settings, mise/dotfiles.toml"
elif [[ -e "$miseSettings" || -L "$miseSettings" ]]; then
  warn "mise uses $miseSettings instead of the shared mise/dotfiles.toml" "remove it, then $reinstall"
else
  warn "mise doesn't use the shared settings in mise/dotfiles.toml" "$reinstall"
fi
# npm/install.sh makes npm skip new releases, as the shared settings do for mise. Report only the
# setting's name: the file can hold tokens.
npmrc=${NPM_CONFIG_USERCONFIG:-$HOME/.npmrc}
if grep -qE '^[[:space:]]*min-release-age[[:space:]]*=[[:space:]]*0[[:space:]]*$' "$npmrc" 2> /dev/null; then
  ok "npm's release cooldown is turned off on this machine, in $npmrc"
elif grep -qE '^[[:space:]]*(min-release-age|before)[[:space:]]*=' "$npmrc" 2> /dev/null; then
  ok "npm's release cooldown, min-release-age or before, is set in $npmrc"
else
  warn "npm installs releases as soon as they're out: $npmrc has no min-release-age" "$reinstall"
fi
# checkMiseTools <file in mise/> <its link in conf.d> <what they are> <tool>...: that mise uses
# the file, and has installed its tools. mise runs in the no-repo folder, so that no project's
# versions apply.
checkMiseTools() {
  local file=$1 link="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/$2" what=$3 tool installed='' missing='' name versions
  shift 3
  if [[ ! "$link" -ef "$repo/mise/$file" ]]; then
    warn "mise doesn't use $what in mise/$file" "$reinstall"
    return
  fi
  for tool in "$@"; do
    versions=
    if [[ -n "$miseReport" ]]; then
      while IFS=$'\t' read -r name versions; do
        if [[ "$name" == "$tool" ]]; then break; fi
        versions=
      done <<< "$miseReport"
    elif (cd "$tempDir/no-repo" && "$misePath" where "$tool" < /dev/null > /dev/null 2>&1); then
      versions=$(cd "$tempDir/no-repo" && "$misePath" current "$tool" < /dev/null 2> /dev/null)
    fi
    if [[ -n "$versions" ]]; then
      installed="$installed, $tool $versions"
    else
      missing="$missing $tool"
    fi
  done
  if [[ -n "$missing" ]]; then
    problem "mise hasn't installed$missing, from mise/$file" "$reinstall"
  else
    ok "mise has $what in mise/$file: ${installed#, }"
  fi
}
# The search tools, everywhere, and the default Node.js, Python and uv outside dev containers,
# which mise/install.sh links and installs; on Omarchy, Node.js and uv only
# (mise/tools.omarchy.toml)
misePath=$([[ -n "$shellProbe" ]] && shellValue tool.mise)
if [[ -n "$misePath" ]]; then
  # Older mise versions and machines without jq can still use where/current.
  miseReport=
  if command -v jq > /dev/null 2>&1; then
    if ! miseJson=$(cd "$tempDir/no-repo" && "$misePath" ls --current --json < /dev/null 2> /dev/null) ||
      ! miseReport=$(jq -r 'to_entries[] | select(.value[0].installed == true)
        | [.key, (.value | map(.version) | join(" "))] | @tsv' <<< "$miseJson"); then
      echo "  Could not read the mise tool list; checking each tool separately." >&2
      miseReport=
    fi
    unset miseJson
  fi
  checkMiseTools search-tools.toml dotfiles-search-tools.toml "the search tools" ripgrep fd yq
  if [[ "${CODESPACES:-}" != true && "${REMOTE_CONTAINERS:-}" != true ]]; then
    if isOmarchy; then
      checkMiseTools tools.omarchy.toml dotfiles-tools.toml "the default Node.js and uv" node uv
    else
      checkMiseTools tools.toml dotfiles-tools.toml "the default Node.js, Python and uv" node python uv
    fi
  fi
  # Omarchy puts mise's shims ahead of /usr/bin for the whole session, so a Python that mise
  # uses everywhere replaces Arch's python3, which Omarchy's own scripts need.
  if isOmarchy && miseGlobalPython=$(cd "$tempDir/no-repo" && "$misePath" current python < /dev/null 2> /dev/null) &&
    [[ -n "$miseGlobalPython" ]]; then
    warn "mise uses Python $miseGlobalPython outside projects, which replaces Arch's python3 that Omarchy's scripts need" "run: mise unuse --global python"
  fi
fi

section "AI tools"
# WSL CI checks the sign-in instructions on a machine deliberately left signed out.
signedOut() {
  if [[ "${DOTFILES_CI_SIGNED_OUT:-}" == 1 ]]; then
    printf '  - %s (expected in CI)\n' "$1"
  else
    warn "$@"
  fi
}
# ai/install.sh installs both agents. findTool prefers the path a new shell finds.
findTool() {
  local found
  found=$(shellValue "tool.$1")
  if [[ -z "$found" ]]; then found=$(command -v "$1" || true); fi
  printf '%s' "$found"
}
claudePath=$(findTool claude)
if [[ -z "$claudePath" ]]; then
  problem "Claude Code (claude) isn't installed" "$reinstall"
else
  claudeVersion=$("$claudePath" --version < /dev/null 2> /dev/null | head -n 1 | awk '{ print $1 }')
  # Older versions have no auth command, and take `claude auth status` as a prompt.
  if ! "$claudePath" --help < /dev/null 2> /dev/null | grep -qE '^ +auth( |$)'; then
    warn "Claude Code ${claudeVersion:-at $claudePath} is too old to say whether it's signed in" "run: claude update"
  elif claudeStatus=$("$claudePath" auth status < /dev/null 2> /dev/null); then
    claudeAuth=$(printf '%s\n' "$claudeStatus" | sed -nE 's/.*"authMethod" *: *"([^"]+)".*/\1/p' | head -n 1)
    ok "Claude Code $claudeVersion, signed in${claudeAuth:+ with $claudeAuth}"
  else
    signedOut "Claude Code $claudeVersion isn't signed in" "run: claude auth login"
  fi
fi
# Copilot and the GitHub MCP server can use the same gh sign-in. Check it only
# when needed, once for this doctor run, never across a login or a new shell.
ghStatus=
ghSignedIn() {
  local path
  if [[ -z "$ghStatus" ]]; then
    path=$(findTool gh)
    if [[ -n "$path" ]] && "$path" auth status -h github.com > /dev/null 2>&1; then
      ghStatus=yes
    else
      ghStatus=no
    fi
  fi
  [[ "$ghStatus" == yes ]]
}
copilotPath=$(findTool copilot)
if [[ -z "$copilotPath" ]]; then
  problem "GitHub Copilot CLI (copilot) isn't installed" "$reinstall"
else
  copilotVersion=$("$copilotPath" --version < /dev/null 2> /dev/null | head -n 1 | sed -nE 's/.* ([0-9][^ ]*[0-9]).*/\1/p')
  # Copilot CLI can't say whether it's signed in. It uses a token variable, then its own
  # sign-in (copilot login), then gh's.
  tokenVariable=
  for name in COPILOT_GITHUB_TOKEN GH_TOKEN GITHUB_TOKEN; do
    if [[ -z "$tokenVariable" && -n "${!name:-}" ]]; then tokenVariable=$name; fi
  done
  if [[ -n "$tokenVariable" ]]; then
    ok "GitHub Copilot CLI $copilotVersion, using the token in \$$tokenVariable"
  elif ghSignedIn; then
    ok "GitHub Copilot CLI $copilotVersion, which can use gh's sign-in"
  else
    signedOut "GitHub Copilot CLI $copilotVersion may not be signed in: gh isn't, and no token variable is set" "run: gh auth login, or copilot login"
  fi
fi
# claude/install.sh adds the shared status line and notification hook to Claude Code's settings.
claudeSettings="$claudeHome/settings.json"
if ! command -v jq > /dev/null 2>&1; then
  warn "jq isn't installed, so Claude Code's shared settings can't be added or checked" "install jq, then $reinstall"
elif [[ -s "$claudeSettings" ]] && ! jq -e 'type == "object"' "$claudeSettings" > /dev/null 2>&1; then
  warn "Claude Code's settings in $claudeSettings aren't valid JSON" "fix them, then $reinstall"
else
  read -r claudeStatusLine claudeNotify < <( (cat "$claudeSettings" 2> /dev/null || true) | jq -rs --arg repo "$repo" '
    (.[0] // {}) as $settings
    | [ (if $settings.statusLine == null then "none"
         elif $settings.statusLine.command == ($repo + "/claude/statusline.sh") then "shared"
         else "other" end),
        (if any($settings.hooks.Notification[]?.hooks[]?; .command == ($repo + "/claude/notify.sh")) then "shared" else "none" end)
      ] | join(" ")')
  case "$claudeStatusLine" in
    shared) ok "Claude Code shows the shared status line, claude/statusline.sh" ;;
    other) ok "Claude Code shows its own status line, set in $claudeSettings" ;;
    *) warn "Claude Code doesn't show the shared status line" "$reinstall" ;;
  esac
  if [[ "$claudeNotify" == shared ]]; then
    ok "Claude Code in a terminal notifies you when it needs you, through claude/notify.sh"
  else
    warn "Claude Code doesn't notify you when it needs you" "$reinstall"
  fi
fi
# mcp/install.sh adds the shared MCP servers in mcp/servers.json to both agents.
# shellcheck source=lib/mcp.sh
source "$repo/lib/mcp.sh"
usesGitHubHelper=no
mcpCheck() {
  local agent=$1 config=$2 mode=$3 report helper
  if ! report=$(mcpServerReport "$repo" "$config" "$mode"); then
    warn "$agent's MCP servers can't be checked: $config isn't valid JSON" "fix it, then $reinstall"
    return
  fi
  local mcpShared=() mcpOwn=() mcpMissing=() name state
  while IFS=$'\t' read -r name state helper _; do
    if [[ "$config" == "${claudeConfig:-}" && "$helper" == gh ]]; then usesGitHubHelper=yes; fi
    case "$state" in
      shared) mcpShared+=("$name") ;;
      own) mcpOwn+=("$name") ;;
      *) mcpMissing+=("$name") ;;
    esac
  done <<< "$report"
  if (( ${#mcpShared[@]} )); then ok "$agent has the shared MCP servers: ${mcpShared[*]}"; fi
  if (( ${#mcpOwn[@]} )); then ok "$agent has its own ${mcpOwn[*]} MCP server, set in $config"; fi
  if (( ${#mcpMissing[@]} )); then warn "$agent doesn't have the shared MCP servers: ${mcpMissing[*]}" "$reinstall"; fi
}
if ! command -v jq > /dev/null 2>&1; then
  warn "jq isn't installed, so the shared MCP servers can't be added or checked" "install jq, then $reinstall"
else
  if [[ -n "$claudePath" ]]; then
    claudeConfig="${claudeConfigDir:-$HOME}/.claude.json"
    mcpCheck "Claude Code" "$claudeConfig" claude
    # Each Claude account added in Omarchy has a config home of its own. Omarchy links its
    # settings, instructions and skills to ~/.claude's, and mcp/install.sh adds the servers.
    while IFS= read -r accountHome; do
      mcpCheck "Claude Code's account in $accountHome" "$accountHome/.claude.json" claude
      for shared in settings.json CLAUDE.md skills; do
        if [[ ! "$accountHome/$shared" -ef "$claudeHome/$shared" ]]; then
          warn "Claude Code's account in $accountHome has its own $shared, so it doesn't get the shared one in ~/.claude" "move $accountHome/$shared aside, then run: omarchy-agent-account-state link claude '$accountHome'"
        fi
      done
    done < <(omarchyClaudeHomes)
    # GitHub's server signs in with gh's token, through mcp/github-headers.sh.
    if [[ "$usesGitHubHelper" == yes ]] &&
      [[ -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]] &&
      ! ghSignedIn; then
      signedOut "Claude Code can't sign in to GitHub's MCP server: it uses gh's sign-in, and gh isn't signed in" "run: gh auth login"
    fi
  fi
  if [[ -n "$copilotPath" ]]; then
    mcpCheck "Copilot CLI" "${COPILOT_HOME:-$HOME/.copilot}/mcp-config.json" copilot
  fi
fi
# claude/install.sh makes the profile's CLAUDE.md import the shared instructions.
claudeInstructions="$claudeHome/CLAUDE.md"
claudeImport=$(grep -E '^@.*/claude/CLAUDE\.md$' "$claudeInstructions" 2> /dev/null | head -n 1 || true)
if [[ "$claudeImport" == "@$repo/claude/CLAUDE.md" ]]; then
  ok "Claude Code reads the shared instructions: $claudeInstructions imports claude/CLAUDE.md"
elif [[ -n "$claudeImport" ]]; then
  warn "Claude Code's $claudeInstructions imports ${claudeImport#@} instead of this repo's claude/CLAUDE.md" "remove that line, then $reinstall"
else
  warn "Claude Code doesn't read the shared instructions in claude/CLAUDE.md" "$reinstall"
fi
# ai/install.sh links the same instructions for Copilot CLI.
copilotInstructions="${COPILOT_HOME:-$HOME/.copilot}/instructions/dotfiles.instructions.md"
copilotLink=$(readlink "$copilotInstructions" 2> /dev/null || true)
if [[ "$copilotLink" == "$repo/claude/CLAUDE.md" ]]; then
  ok "Copilot CLI reads the shared instructions: $copilotInstructions links to claude/CLAUDE.md"
elif [[ -n "$copilotLink" ]]; then
  warn "Copilot CLI reads $copilotLink instead of this repo's claude/CLAUDE.md" "$reinstall"
elif [[ -e "$copilotInstructions" ]]; then
  warn "Copilot CLI doesn't read the shared instructions: $copilotInstructions is a file" "move it, then $reinstall"
else
  warn "Copilot CLI doesn't read the shared instructions in claude/CLAUDE.md" "$reinstall"
fi
# skills/install.sh links each shared skill, skills/<name>, into both agents' skills folders.
# skillsCheck <agent> <skills folder>: reports the ones that are linked, that the machine has
# its own of, or that are missing.
skillsCheck() {
  local agent=$1 skillsDir=$2 skill name
  local skillsShared=() skillsOwn=() skillsMissing=()
  for skill in "$repo"/skills/*/SKILL.md; do
    if [[ ! -f "$skill" ]]; then continue; fi
    name=$(basename "$(dirname "$skill")")
    if [[ "$skillsDir/$name" -ef "$repo/skills/$name" ]]; then
      skillsShared+=("$name")
    elif [[ -L "$skillsDir/$name" || -e "$skillsDir/$name" ]]; then
      skillsOwn+=("$name")
    else
      skillsMissing+=("$name")
    fi
  done
  if (( ${#skillsShared[@]} )); then ok "$agent has the shared skills: ${skillsShared[*]}"; fi
  if (( ${#skillsOwn[@]} )); then ok "$agent has its own ${skillsOwn[*]} skill, in $skillsDir"; fi
  if (( ${#skillsMissing[@]} )); then warn "$agent doesn't have the shared skills: ${skillsMissing[*]}" "$reinstall"; fi
}
skillsCheck "Claude Code" "$claudeHome/skills"
skillsCheck "Copilot CLI" "${COPILOT_HOME:-$HOME/.copilot}/skills"
# ai/install.sh links the AI shortcuts from ~/.local/bin.
missingShortcuts=
for shortcut in ai-command git-ai-commit; do
  if [[ "$(readlink "$HOME/.local/bin/$shortcut" 2> /dev/null)" != "$repo/ai/$shortcut" ]]; then
    missingShortcuts+=" $shortcut"
  fi
done
if [[ -z "$missingShortcuts" ]]; then
  ok "AI shortcuts: ai-command, git ai-commit, and Ctrl+X Ctrl+A in $shellName and PowerShell"
else
  warn "AI shortcuts not linked from ~/.local/bin:$missingShortcuts" "$reinstall"
fi

if [[ "$(uname -s)" == Darwin ]]; then
  section "Homebrew"
  brewCommand=$(command -v brew || true)
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [[ -z "$brewCommand" && -x "$candidate" ]]; then brewCommand=$candidate; fi
  done
  if [[ -z "$brewCommand" ]]; then
    warn "Homebrew isn't installed, so nothing in brew/Brewfile is" "install it from https://brew.sh, then $reinstall"
  else
    # Only what's missing: brew/install.sh doesn't upgrade, so outdated packages are fine.
    brewMissing=$(HOMEBREW_NO_AUTO_UPDATE=1 "$brewCommand" bundle check --no-upgrade --verbose --file="$repo/brew/Brewfile" 2>&1 |
      sed -nE 's/^→ (Formula|Cask|Tap) ([^ ]+) needs to be installed.*/\2/p' | tr '\n' ' ' | sed 's/ $//')
    if [[ -n "$brewMissing" ]]; then
      warn "missing from brew/Brewfile: $brewMissing" "$reinstall"
    else
      ok "everything in brew/Brewfile is installed"
    fi
    # As a new terminal starts it: a login shell, from a clean environment.
    if env -i HOME="$HOME" USER="${USER:-}" PATH=/usr/bin:/bin:/usr/sbin:/sbin zsh -l -c 'command -v brew' > /dev/null 2>&1 < /dev/null; then
      ok "new terminals have Homebrew on PATH"
    else
      warn "new terminals don't have Homebrew on PATH, so they don't find what it installs" "$reinstall"
    fi
  fi
fi

section "Ghostty"
# ghostty/install.sh links the shared config where Ghostty reads it, unless Ghostty has
# settings of its own in one of the two files it reads.
ghosttyDir="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty"
ghosttyConfig="$ghosttyDir/config.ghostty"
ghosttyOwn=
for ownConfig in "$ghosttyConfig" "$ghosttyDir/config"; do
  if [[ -z "$ghosttyOwn" && -f "$ownConfig" ]] && grep -qvE '^[[:space:]]*(#|$)' "$ownConfig"; then
    ghosttyOwn=$ownConfig
  fi
done
if [[ "$ghosttyConfig" -ef "$repo/ghostty/config.ghostty" ]]; then
  ok "Ghostty uses the shared config: $ghosttyConfig links to ghostty/config.ghostty"
elif [[ -n "$ghosttyOwn" ]]; then
  warn "Ghostty uses its own settings in $ghosttyOwn, not the shared config" "move them to $ghosttyDir/local.ghostty, remove $ghosttyOwn, then $reinstall"
else
  warn "Ghostty doesn't use the shared config in ghostty/config.ghostty" "$reinstall"
fi
# The macOS app doesn't put its command on PATH, outside of Ghostty's own terminals.
ghosttyPath=$(command -v ghostty || true)
for candidate in /Applications/Ghostty.app/Contents/MacOS/ghostty "$HOME/Applications/Ghostty.app/Contents/MacOS/ghostty"; do
  if [[ -z "$ghosttyPath" && -x "$candidate" ]]; then ghosttyPath=$candidate; fi
done
if [[ -n "$ghosttyPath" ]]; then
  ghosttyVersion=$("$ghosttyPath" +version < /dev/null 2> /dev/null | sed -nE 's/^ *- version: //p' | head -n 1)
  # This machine's own settings, in local.ghostty, included.
  if ghosttyErrors=$("$ghosttyPath" +validate-config < /dev/null 2>&1); then
    ok "Ghostty ${ghosttyVersion:-at $ghosttyPath} accepts its config"
  else
    problem "Ghostty ${ghosttyVersion:-at $ghosttyPath} finds errors in its config, such as: $(printf '%s\n' "$ghosttyErrors" | head -n 1)" "see them all: '$ghosttyPath' +validate-config"
  fi
fi

# Only in Terminal itself: from another app, macOS would ask whether that app may control it.
if [[ "${TERM_PROGRAM:-}" == Apple_Terminal ]]; then
  section "Terminal.app"
  if terminalFont=$(osascript -l JavaScript "$repo/fonts/terminal-font.js" check 2> /dev/null); then
    IFS=$'\t' read -r terminalFontStatus terminalProfile terminalFontName <<< "$terminalFont"
    if [[ "$terminalFontStatus" == has ]]; then
      ok "Terminal's $terminalProfile profile uses $terminalFontName, which has the prompt's Powerline glyphs"
    else
      warn "Terminal's $terminalProfile profile uses $terminalFontName, which lacks the prompt's Powerline glyphs, so they show as boxes" "in Terminal, $reinstall"
    fi
  else
    warn "couldn't read the font of Terminal's default profile" "in Terminal's settings, give its default profile a font with Powerline glyphs, such as MesloLGS NF"
  fi
fi

section "Environment variables"
envLine="if [ -r '$repo/env/env.sh' ]; then . '$repo/env/env.sh'; fi"
envLoads=$(grep -cxF "$envLine" "$HOME/.profile" 2> /dev/null)
if [[ "$envLoads" == 1 ]]; then
  ok "Your ~/.profile sources env/env.sh"
elif [[ "${envLoads:-0}" == 0 ]]; then
  problem "Your ~/.profile doesn't source env/env.sh" "$reinstall"
else
  warn "Your ~/.profile sources env/env.sh $envLoads times" "remove the extra lines from ~/.profile"
fi
# On Omarchy, env/install.sh gives the desktop session the variables through uwsm.
if isOmarchy; then
  uwsmEnv="${XDG_CONFIG_HOME:-$HOME/.config}/uwsm/env.d/dotfiles"
  if ! grep -qxF "$envLine" "$uwsmEnv" 2> /dev/null; then
    problem "The desktop session doesn't get the variables in env/env.sh, since $uwsmEnv doesn't source it" "$reinstall"
  elif ! systemctl --user show-environment 2> /dev/null | grep -qxF "DOTFILESPATH=$repo"; then
    warn "$uwsmEnv gives the desktop session the variables, but this session started before it did" "log out and back in"
  else
    ok "The desktop session gets the variables, through $uwsmEnv"
  fi
fi
if [[ ! -f "$envLocal" ]]; then
  problem "No ~/.config/dotfiles/env.local for this machine's variables" "$reinstall"
else
  ok "Found ~/.config/dotfiles/env.local, which sets $(plural "$(printf '%s' "$envLocalNames" | grep -c .)" variable)"
  # The installer writes go-settings-moved once it has moved the Go settings env/env.sh used to
  # set, or listed their names. If it can't write that, env.local still has the names.
  if [[ ! -e "$HOME/.config/dotfiles/go-settings-moved" ]] &&
    ! { LC_ALL=C grep -q GOPROXY "$envLocal" && LC_ALL=C grep -q GONOSUMDB "$envLocal"; } 2> /dev/null; then
    warn "env/env.sh no longer sets the Go module proxy settings, and the installer hasn't moved this machine's to env.local yet, so new shells don't get them" "run: dotfiles update"
  fi
fi
if [[ -n "$shellProbe" ]]; then
  if ! missing=$(missingEnvNames "$shellProbe"); then
    problem "Couldn't compare $shellName's variables with env/env.sh and env.local" "check $envLocal"
  elif [[ -n "$missing" ]]; then
    problem "$shellName doesn't get these variables from env/env.sh and env.local:$missing" "use plain export NAME=value lines in env.local"
  elif [[ -n "$envNames" ]]; then
    ok "$shellName gets the variables in env/env.sh and env.local"
  fi
fi

section "PowerShell"
if ! command -v pwsh > /dev/null; then
  ok "not installed, so nothing to check"
else
  profileLink="$HOME/.config/powershell/Microsoft.PowerShell_profile.ps1"
  if [[ "$(readlink "$profileLink")" == "$repo/pwsh/Microsoft.PowerShell_profile.ps1" ]]; then
    ok "the profile links to pwsh/Microsoft.PowerShell_profile.ps1"
  else
    problem "$profileLink doesn't link to pwsh/Microsoft.PowerShell_profile.ps1" "$reinstall"
  fi
  {
    cat <<'EOF'
"z=$([int][bool](Get-Command z -ErrorAction Ignore))"
"mise=$env:MISE_SHELL"
"localBin=$([int](($env:PATH -split [IO.Path]::PathSeparator) -contains (Join-Path $HOME '.local/bin')))"
"errors=$($Error.Count)"
EOF
    for name in $envNames; do printf "\"env.%s=\$env:%s\"\n" "$name" "$name"; done
  } > "$tempDir/probe.ps1"
  pwshProbe=$(cd "$HOME" && pwsh -NoLogo -NonInteractive -File "$tempDir/probe.ps1" < /dev/null 2> /dev/null)
  pwshValue() { printf '%s\n' "$pwshProbe" | sed -n "s/^$1=//p" | tail -n 1; }
  pwshErrors=$(pwshValue errors)
  if [[ "${pwshErrors:-x}" == 0 ]]; then
    ok "the profile loads without errors"
  else
    problem "the profile reported $(plural "${pwshErrors:-unknown}" error) as it loaded" "to see them, run in pwsh: \$Error"
  fi
  if ! missing=$(missingEnvNames "$pwshProbe"); then
    problem "Couldn't compare PowerShell's variables with env/env.sh and env.local" "check $envLocal"
  elif [[ -n "$missing" ]]; then
    problem "it doesn't get these variables from env/env.sh and env.local:$missing" "use plain export NAME=value lines, without \$variables, in env.local"
  elif [[ -n "$envNames" ]]; then
    ok "it gets the variables in env/env.sh and env.local"
  fi
  if [[ "$(pwshValue localBin)" == 1 ]]; then
    ok "it has ~/.local/bin on PATH"
  else
    problem "the profile doesn't add ~/.local/bin to PATH" "$reinstall"
  fi
  if [[ "$(pwshValue z)" == 1 ]]; then
    ok "it has zoxide's z"
  else
    problem "it doesn't have zoxide's z" "$reinstall"
  fi
  if [[ -n "$(shellValue tool.mise)" ]]; then
    if [[ -n "$(pwshValue mise)" ]]; then
      ok "it activates mise"
    else
      problem "it doesn't activate mise" "$reinstall"
    fi
  fi
fi

if [[ "$(uname -s)" == Darwin && "${DOTFILES_DEFER_ADMIN_CHECK:-}" != 1 ]]; then
  section "macOS admin steps"
  if ! "$repo/admin.sh" --check; then
    warnings=$((warnings + 1))
  fi
fi

printf '\n'
if [[ "$problems" == 0 && "$warnings" == 0 ]]; then
  printf '%sEverything looks good.%s\n' "$green" "$reset"
else
  printf '%s, %s\n' "$(plural "$problems" problem)" "$(plural "$warnings" warning)"
fi
if [[ "$problems" -gt 0 ]]; then
  exit 1
fi
