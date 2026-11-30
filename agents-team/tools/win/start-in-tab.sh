#!/usr/bin/env bash
# Usage: [TEAM_ROLE_MODEL=…] start-in-tab.sh <role|"task <folder> <prompt-file>"> [T<n>]
# Team tabs live in their own Windows Terminal window (TEAM_WINDOW, default agents-team), never the coordinator's.
# At most 2 panes per tab: split a team tab with one live pane, else open a new tab. Exited panes close themselves.
set -euo pipefail
role=${1:?role}; want=${2:-}
source "$(dirname "$0")/lib-win.sh"
prune
bash_exe="$(cygpath -w /usr/bin/bash.exe)"
read -r -a args <<< "$role"
run=("$bash_exe" -l "$(cygpath -w "$win/run-pane.sh")")

# Fail early, in this shell, if the role's folder is missing.
bash "$win/../start-role.sh" --dir "${args[@]}" > /dev/null

panes() { find "$state" -maxdepth 1 -name "$1.*" | wc -l; }
tags=$(find "$state" -maxdepth 1 -type f -printf '%f\n' | cut -d. -f1 | sort -u -V)

for t in ${want:-$tags}; do
  (( $(panes "$t") < 2 )) || continue
  idx=$(powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$win/tabs.ps1")" | grep -n "^$t " | head -1 | cut -d: -f1 || true)
  [[ -n $idx ]] || { echo "tab $t not found in the $team_window window; skipped" >&2; continue; }
  wt -w "$team_window" focus-tab -t $(( idx - 1 )) \; split-pane -V --title "$t ${args[0]}" --suppressApplicationTitle -d "$(cygpath -w "$root")" "${run[@]}" "$t" "${args[@]}"
  echo "started $role in a new pane of tab $t"; exit 0
done
[[ -z $want ]] || { echo "tab $want is full or missing" >&2; exit 3; }

last=$(echo "$tags" | sed 's/^T//' | grep -E '^[0-9]+$' | sort -n | tail -1 || true)
n=$(( ${last:-0} + 1 ))
wt -w "$team_window" new-tab --title "T$n ${args[0]}" --suppressApplicationTitle -d "$(cygpath -w "$root")" "${run[@]}" "T$n" "${args[@]}"
echo "started $role in a new tab T$n"
