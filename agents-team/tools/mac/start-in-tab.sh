#!/usr/bin/env bash
# Usage: [TEAM_ROLE_MODEL=…] [TEAM_ROLE_FLAGS=…] [TEAM_ROLE_EFFORT=…] start-in-tab.sh <role | "task <folder> <prompt-file>"> [tab]
# Project settings (TEAM_PREFIX, TEAM_TEST_CMD, …) come from agents-team/team.env, which start-role.sh reads in the new pane.
# Starts a role in a team tab of the coordinator's iTerm2 window, never in the coordinator's own tab.
# At most 2 panes per tab: reuse an idle pane, else split a one-pane tab, else open a new tab.
# A new shell needs ~3 s: at 1.5 s a stray key once reached zsh first and turned "exec" into "nexec".
set -euo pipefail
role=${1:?role}; want=${2:-}
tools="$(cd "$(dirname "$0")/.." && pwd)"
source "$(dirname "$0")/lib-mac.sh"
envs=""
for v in TEAM_ROLE_MODEL TEAM_ROLE_FLAGS TEAM_ROLE_COMPACT TEAM_PERMISSION_MODE TEAM_CACHE_TTL TEAM_ROLE_EFFORT TEAM_PREFIX TEAM_HOST; do
  [[ -n ${!v:-} ]] && envs+="$v='${!v}' "
done
cmd="${envs}exec '$tools/start-role.sh' $role"

ct=$(osa 'return ct')
tabs=$(osa 'return (count of tabs)')
first=1; last=$tabs
[[ -n $want ]] && { first=${want#T}; last=$first; }

# A write into an idle pane can leave it idle: confirm a claude pid, retry once, else fail.
confirm() {  # <tab> <pane> <label>
  local tty i n
  tty=$(osa "return tty of session $2 of tab $1")
  for n in 1 2; do
    for (( i = 0; i < 15; i++ )); do
      [[ -n $(claude_on_tty "$tty") ]] && { echo "started $role in T$1.$2$3"; exit 0; }
      sleep 1
    done
    (( n == 1 )) && idle_tty "$tty" && osa "tell session $2 of tab $1 to write text \"$cmd\"" >/dev/null
  done
  echo "FAILED: no claude in T$1.$2 after a retry; check it with list-panes.sh" >&2; exit 4
}

for (( t = first; t <= last; t++ )); do
  (( t > tabs )) && break
  (( t == ct )) && { [[ -n $want ]] && { echo "refusing: tab $t is the coordinator's" >&2; exit 3; }; continue; }
  panes=$(osa "return (count of sessions of tab $t)")
  for (( p = 1; p <= panes; p++ )); do
    if idle_tty "$(osa "return tty of session $p of tab $t")"; then
      osa "tell session $p of tab $t to write text \"$cmd\"" >/dev/null
      confirm "$t" "$p" ""
    fi
  done
  if (( panes < 2 )); then
    osa "tell session 1 of tab $t to set s to (split vertically with default profile)
delay 3
tell s to write text \"$cmd\"" >/dev/null
    confirm "$t" 2 " (new pane)"
  fi
done

osa "set newTab to (create tab with default profile)
delay 3
tell current session of newTab to write text \"$cmd\"" >/dev/null
confirm "$(( tabs + 1 ))" 1 " (new tab)"
