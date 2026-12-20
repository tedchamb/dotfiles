#!/usr/bin/env bash

# Claude Code's Notification hook, which claude/install.sh adds to ~/.claude/settings.json.
# When Claude Code in a terminal needs you, such as to approve a command or because it
# finished a minute ago, this asks the terminal to show a desktop notification.
#
# Hooks have no terminal of their own, so this prints the escape sequence as
# {"terminalSequence": "..."} and Claude Code writes it to the terminal. Claude Code does
# that only in an interactive terminal session, so the desktop app and IDEs, which notify
# by themselves, get nothing extra. It works over SSH too.

if ! command -v jq > /dev/null 2>&1; then
  # Ring the bell.
  printf '{"terminalSequence":"\\u0007"}\n'
  exit 0
fi

# Only the notifications that need you. Older versions send no notification_type. jq for
# Windows ends its output with CRLF when Git Bash runs it.
# Remove control characters before joining so fields cannot break the terminal
# sequence or introduce a field separator.
IFS=$'\x1f' read -r notificationType folder body < <(jq -r '
  [.notification_type // "", .cwd // "", .message // "Claude Code needs your attention"]
  | map(tostring | gsub("[\u0000-\u001f]"; "")) | join("\u001f")' 2> /dev/null)
body=${body%$'\r'}
case "$notificationType" in
  "" | permission_prompt | idle_prompt | elicitation_dialog | elicitation_url_dialog | agent_needs_input | agent_completed) ;;
  *) exit 0 ;;
esac

# Claude Code on Windows gives the folder with backslashes, such as C:\Users\me\dotfiles.
if [[ "$folder" == [A-Za-z]:\\* ]]; then folder=${folder//\\//}; fi
title="Claude Code${folder:+: ${folder##*/}}"

# foot, Omarchy's terminal, sets no variable of its own, and Omarchy sets its TERM to
# xterm-256color. On Linux, look for it among the processes this runs under instead.
inFoot() {
  local pid=$PPID comm stat
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if [[ -z "$pid" || "$pid" -le 1 ]] || ! read -r comm 2> /dev/null < "/proc/$pid/comm"; then
      return 1
    fi
    if [[ "$comm" == foot || "$comm" == footclient ]]; then
      return 0
    fi
    read -r stat < "/proc/$pid/stat" || return 1
    stat=${stat##*) }  # the fields after the command name, which can have spaces
    read -r _ pid _ <<< "$stat" || return 1
  done
  return 1
}

# Each terminal reads its own notification sequence. A terminal that reads none of them,
# or one this can't tell (such as over SSH, which doesn't pass TERM_PROGRAM), gets the bell.
if [[ "${TERM_PROGRAM:-}" == ghostty || "${TERM_PROGRAM:-}" == WarpTerminal || "${TERM:-}" == rxvt* || "${TERM:-}" == foot* ]] ||
  { [[ -z "${TERM_PROGRAM:-}" && -z "${SSH_CONNECTION:-}" ]] && inFoot; }; then
  # OSC 777, whose fields are separated by semicolons; foot reads it too
  sequence=$(printf '\033]777;notify;%s;%s\007' "${title//;/,}" "$body")
elif [[ "${TERM_PROGRAM:-}" == iTerm.app || "${TERM_PROGRAM:-}" == WezTerm || -n "${WT_SESSION:-}" || -n "${ConEmuPID:-}" ]]; then
  # OSC 9, for iTerm2, WezTerm, Windows Terminal (WSL) and ConEmu
  sequence=$(printf '\033]9;%s: %s\007' "$title" "$body")
elif [[ -n "${KITTY_WINDOW_ID:-}" ]]; then
  # OSC 99, for kitty
  sequence=$(printf '\033]99;;%s: %s\007' "$title" "$body")
else
  sequence=$'\a'
fi
jq -nc --arg sequence "$sequence" '{terminalSequence: $sequence}'
