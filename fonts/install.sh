#!/usr/bin/env bash

# shellcheck source=./lib/system-packages.sh
source "$DOTFILESPATH/lib/system-packages.sh"

installSystemPackage fonts-powerline powerline-fonts

# In Terminal.app, the zsh prompt's Powerline glyphs show as boxes unless the profile's font
# has them. Set the default profile's font to MesloLGS NF, which brew/Brewfile installs, unless
# its font has them already. Only when this runs in Terminal itself: from another app, macOS
# would ask whether that app may control Terminal, and in CI there's no one to answer.
if [[ "${TERM_PROGRAM:-}" == Apple_Terminal ]]; then
  if terminalFont=$(osascript -l JavaScript "$DOTFILESPATH/fonts/terminal-font.js" set); then
    IFS=$'\t' read -r terminalFontStatus terminalProfile terminalFontBefore <<< "$terminalFont"
    case "$terminalFontStatus" in
      set) echo "Terminal's $terminalProfile profile now uses MesloLGS NF, instead of $terminalFontBefore" ;;
      missing) echo "MesloLGS NF isn't installed, so Terminal's $terminalProfile profile still uses $terminalFontBefore" ;;
    esac
  else
    echo "Couldn't check the font of Terminal's default profile; set it to MesloLGS NF in Terminal's settings"
  fi
fi
