#!/usr/bin/env bash

# Links each skill in this folder, skills/<name>/SKILL.md, into the personal skills folders of
# Claude Code (~/.claude/skills) and GitHub Copilot CLI (~/.copilot/skills), so both agents
# can use it in every project on this machine. Rerunning it links new skills, and removes the
# links to skills that are no longer here. A skill of the machine's own with the same name as
# a shared one is left in place.

set -e

scriptDir=$(cd "$(dirname "$0")" && pwd -P)
# shellcheck source=lib/claude-homes.sh
source "$scriptDir/../lib/claude-homes.sh"

# linkSkills <agent> <skills folder>
linkSkills() {
  local agent=$1 skillsDir=$2 skill name link
  local linked=()
  # Copilot CLI won't use a folder that other users can write to; see ai/install.sh.
  (umask 022 && mkdir -p "$skillsDir")
  for link in "$skillsDir"/*; do
    if [[ -L "$link" && ! -e "$link" && "$(readlink "$link")" == "$scriptDir/"* ]]; then
      rm "$link"
      echo "Removed $link, since its skill is no longer in skills/"
    fi
  done
  for skill in "$scriptDir"/*/SKILL.md; do
    if [[ ! -f "$skill" ]]; then continue; fi
    name=$(basename "$(dirname "$skill")")
    link="$skillsDir/$name"
    if [[ "$link" -ef "$scriptDir/$name" ]]; then
      linked+=("$name")
    elif [[ -L "$link" || -e "$link" ]]; then
      echo "warning: $agent keeps its own $name skill, at $link" >&2
    else
      ln -s "$scriptDir/$name" "$link"
      linked+=("$name")
    fi
  done
  echo "$agent has the shared skills: ${linked[*]}"
}

linkSkills "Claude Code" "$claudeHome/skills"
linkSkills "Copilot CLI" "${COPILOT_HOME:-$HOME/.copilot}/skills"
