#!/usr/bin/env bash
# se-harness.sh â€” a stable way to run a se-harness script from your own terminal.
#
#   bash tools/harness/se-harness.sh approve-requirement REQ-007
#   bash tools/harness/se-harness.sh approve-eval-change rubric <feature>
#
# /harness-init vendors the plugin's scripts/ (this file included) into the project's
# tools/harness/. The commands the harness asks a human to run (approving a requirement, an eval
# rubric) then point here, not at the plugin cache, whose path carries the plugin version and
# stops existing after the next update.
#
# Finds the script: beside this file first (the vendored tools/harness/, or the plugin's own
# scripts/), else the newest installed se-harness-copilot plugin under ~/.copilot or
# ~/.vscode/agent-plugins.

set -u
name="${1:-}"
case "$name" in
  ""|*[!a-z0-9-]*) echo "usage: se-harness.sh <script-name> [args...]   e.g. approve-requirement REQ-007" >&2; exit 1 ;;
esac
shift
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -f "$here/$name.sh" ] && [ "$(basename "$0")" != "$name.sh" ]; then
  exec bash "$here/$name.sh" "$@"
fi

# Newest plugin copy that has the script: sort the candidates by the version in their
# plugin.json (major.minor.patch), falling back to path order when there is none.
dir=$(find "$HOME/.copilot" "$HOME/.vscode/agent-plugins" -type f \
        -path "*se-harness-copilot*/scripts/$name.sh" 2>/dev/null |
      while IFS= read -r s; do
        d="${s%/scripts/$name.sh}"
        v=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([0-9][0-9.]*\)".*/\1/p' "$d/plugin.json" 2>/dev/null | head -n 1)
        printf '%s\t%s\n' "${v:-0.0.0}" "$d"
      done | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1 | cut -f2)
[ -n "$dir" ] && [ -f "$dir/scripts/$name.sh" ] || { echo "se-harness.sh: can't find the se-harness-copilot plugin's $name.sh (vendor it with /harness-init, or install the plugin)" >&2; exit 1; }
exec bash "$dir/scripts/$name.sh" "$@"
