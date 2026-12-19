#!/usr/bin/env bash

# Sourced by the installers that need a package from the Linux distribution: install.sh,
# zsh/install.sh and fonts/install.sh. Supports apt (Debian, Ubuntu, WSL, Codespaces) and
# pacman (Arch, and Omarchy, which is built on it). On macOS, brew/Brewfile installs
# packages instead, so these do nothing there.

# The package manager on this machine: apt, pacman, or empty for none we support.
systemPackageManager() {
  if [[ "$(uname -s)" != Linux ]]; then
    return 0
  elif command -v apt-get &> /dev/null; then
    echo apt
  elif command -v pacman &> /dev/null; then
    echo pacman
  fi
}

# installSystemPackage <apt package> <pacman package>
#
# Installs the package, if it isn't already, with this machine's package manager. Give an
# empty name for a manager that has no such package. On a Linux with neither manager, it
# warns and goes on, and dotfiles doctor reports what's missing.
installSystemPackage() {
  local aptPackage=$1 pacmanPackage=$2
  case "$(systemPackageManager)" in
    apt)
      # dpkg -s also succeeds for removed packages that still have configuration files.
      if [[ -n "$aptPackage" && "$(dpkg-query -W -f='${db:Status-Status}' "$aptPackage" 2> /dev/null)" != installed ]]; then
        # Share one successful refresh across bootstrap, install and its child installers.
        if [[ "${DOTFILES_APT_UPDATED:-}" != 1 ]]; then
          sudo apt-get update || return 1
          export DOTFILES_APT_UPDATED=1
        fi
        sudo apt-get install -y "$aptPackage"
      fi
      ;;
    pacman)
      # Refreshing without upgrading (pacman -Sy) risks unsupported partial upgrades.
      if [[ -n "$pacmanPackage" ]] && ! pacman -Q "$pacmanPackage" &> /dev/null; then
        sudo pacman -S --needed --noconfirm "$pacmanPackage"
      fi
      ;;
    *)
      if [[ "$(uname -s)" == Linux ]]; then
        echo "warning: no apt or pacman here, so install ${aptPackage:-$pacmanPackage} yourself" >&2
      fi
      ;;
  esac
}

# Whether this is Omarchy (https://omarchy.org), which sets up its shell in bash. There, the
# installer keeps bash as the login shell, and skips zsh, Oh My Zsh and the powerline fonts.
isOmarchy() {
  [[ "$(uname -s)" == Linux && -r "${OMARCHY_PATH:-/usr/share/omarchy}/default/bash/rc" ]]
}
