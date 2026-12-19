#!/usr/bin/env bash

# Installs VS Code extensions: Claude Code from the Marketplace, which VS Code then keeps up
# to date, and mine that are not on the Marketplace, from the .vsix attached to their latest
# GitHub release. Skips when VS Code is absent. An extension that fails to install gets a
# warning, and doesn't stop ./install.sh.

set -e

codeCli=$(command -v code || true)
if [[ -z "$codeCli" && -x "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" ]]; then
    # VS Code is installed but its shell command has not been added to PATH yet.
    codeCli="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
fi

if [[ -z "$codeCli" ]]; then
    echo "VS Code not found; skipping VS Code extensions"
    exit 0
fi

# Codespaces and other dev containers have a code command that works only in a terminal of
# a connected VS Code window. Elsewhere, such as while a codespace runs this installer, it
# exits with "code or code-insiders is not installed".
if ! "$codeCli" --version > /dev/null 2>&1; then
    echo "VS Code's code command doesn't work here ($codeCli); skipping VS Code extensions"
    exit 0
fi
if ! extensions=$("$codeCli" --list-extensions --show-versions); then
    echo "warning: couldn't list VS Code extensions; skipping VS Code extensions" >&2
    exit 0
fi
extensions=${extensions//$'\r'/}

# In WSL, code is usually Windows' VS Code, which won't open a file under \\wsl.localhost
# (ERR_UNC_HOST_NOT_ALLOWED). For it, download each .vsix to Windows' temp folder instead, and
# give VS Code its Windows path. In a VS Code WSL window's terminal, code is the WSL server's
# own command, which takes Linux paths.
windowsTempDir=
if [[ -n "${WSL_DISTRO_NAME:-}" && "$codeCli" == /mnt/* ]]; then
    if ! windowsTemp=$(cmd.exe /d /c 'echo %TEMP%' 2> /dev/null) || [[ -z "$windowsTemp" ]] ||
        ! windowsTempDir=$(wslpath -u "${windowsTemp%$'\r'}" 2> /dev/null) || [[ ! -d "$windowsTempDir" ]]; then
        echo "warning: couldn't find Windows' temp folder, so VS Code may refuse the extensions downloaded here" >&2
        windowsTempDir=
    fi
fi

dotfilesPath="${DOTFILESPATH:-$(cd "$(dirname "$0")/.." && pwd -P)}"
# shellcheck source=lib/github-release.sh
source "$dotfilesPath/lib/github-release.sh"

# installExtensionFromGitHubRelease <owner/repo> <publisher.extension> <asset name> <latest tag>
installExtensionFromGitHubRelease() {
    local repo=$1
    local extensionId=$2
    local assetName=$3

    local latestTag=$4
    if [[ -z "$latestTag" ]]; then
        echo "warning: couldn't find the latest release of $repo, so $extensionId wasn't installed or updated" >&2
        return 0
    fi
    local latestVersion=${latestTag#v}

    local installedVersion
    installedVersion=$(awk -F@ -v id="$extensionId" '$1 == id { print $2 }' <<< "$extensions")
    if [[ "$installedVersion" == "$latestVersion" ]]; then
        echo "$extensionId $installedVersion is already installed"
        return 0
    fi

    echo "Installing $extensionId $latestVersion from https://github.com/$repo/releases/tag/$latestTag"
    local tempDir vsixArgument tempArgs=(-d)
    if [[ -n "$windowsTempDir" ]]; then tempArgs+=(-p "$windowsTempDir"); fi
    if ! tempDir=$(mktemp "${tempArgs[@]}") || [[ ! -d "$tempDir" ]]; then
        echo "warning: couldn't create a temporary folder for $extensionId; skipping it" >&2
        return 0
    fi
    vsixArgument=$tempDir/$assetName
    if [[ -n "$windowsTempDir" ]] && ! vsixArgument=$(wslpath -w "$vsixArgument"); then
        echo "warning: couldn't get a Windows path for $extensionId; skipping it" >&2
    elif ! curl -fsSL --retry 5 -o "$tempDir/$assetName" "https://github.com/$repo/releases/download/$latestTag/$assetName" ||
        ! "$codeCli" --install-extension "$vsixArgument" --force; then
        echo "warning: couldn't install $extensionId $latestVersion" >&2
    fi
    if ! rm -f "$tempDir/$assetName" || ! rmdir "$tempDir"; then
        echo "warning: couldn't clean up $tempDir after installing $extensionId" >&2
    fi
}

# Claude Code. GitHub Copilot comes with VS Code: its Copilot Chat extension is built in, and
# gives inline suggestions too. Installing it, or the older GitHub.copilot extension that
# depends on it, from the Marketplace fails, because VS Code won't replace a built-in
# extension with an older version. `code --list-extensions` doesn't list built-in ones.
if grep -qiE '^anthropic\.claude-code(@|$)' <<< "$extensions"; then
    echo "anthropic.claude-code is already installed"
elif ! "$codeCli" --install-extension anthropic.claude-code; then
    echo "warning: couldn't install the Claude Code extension, anthropic.claude-code" >&2
fi

# Look up both tags together, but never run two extension installs at once.
{
    courierTag=$(latestGitHubRelease tedchamb/vscode-courier) || courierTag=
    IFS= read -r pinpointTag <&3 || pinpointTag=
} 3< <(latestGitHubRelease tedchamb/vscode-pinpoint)
installExtensionFromGitHubRelease tedchamb/vscode-pinpoint tedchamb.pinpoint pinpoint.vsix "$pinpointTag"
installExtensionFromGitHubRelease tedchamb/vscode-courier tedchamb.courier courier.vsix "$courierTag"
