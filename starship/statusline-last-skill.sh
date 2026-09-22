#!/bin/sh
# Extract the last Claude Code Skill invoked in the current session, for
# display in the Starship status line (see ~/.config/starship.toml,
# [custom.claude_skill] module, referenced from the "claude-code" profile).
#
# The statusLine JSON input has no field for the active/last skill, so this
# locates the most recently written transcript for the current project
# directory and greps it for the last "Skill" tool_use entry.
#
# Caveat: "most recently written transcript in this project" is a heuristic,
# not an exact session match — if several sessions of the same project are
# active at once, the one that rendered its status line last wins.

project_slug=$(pwd | tr '/' '-')
transcript_dir="$HOME/.claude/projects/$project_slug"

transcript=$(ls -t "$transcript_dir"/*.jsonl 2>/dev/null | head -n1)
[ -z "$transcript" ] && exit 0

# Only scan the tail of the file for performance on long-running sessions.
match=$(tail -c 2000000 "$transcript" 2>/dev/null \
  | grep -ao '"name":"Skill","input":{[^}]*}' \
  | tail -n1)
[ -z "$match" ] && exit 0

skill=$(printf '{%s}' "$match" | jq -r '.input | to_entries[0].value // empty' 2>/dev/null)
[ -n "$skill" ] && printf '%s' "$skill"
