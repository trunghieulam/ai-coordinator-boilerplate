#!/usr/bin/env bash
# Usage: run-pane.sh <tag> <role> [args…]   (started by start-in-tab.sh inside a new Windows Terminal pane)
# Records the pane in claude-locks/win-panes/<tag>.<winpid>, runs start-role.sh, then exits 0 so the pane closes.
tag=${1:?tag}; shift
source "$(dirname "$0")/lib-win.sh"
args=(); for a in "$@"; do [[ $a =~ ^[A-Za-z]:[/\\] ]] && a=$(cygpath -u "$a"); args+=("$a"); done
set -- "${args[@]}"
me=$(cat /proc/$$/winpid)
f="$state/$tag.$me"
log="$state/../win-panes.log"
echo "$*" > "$f"
trap 'rm -f "$f"' EXIT
echo "$(date '+%F %T') $tag.$me start: $*" >> "$log"
# Windows Terminal hands the pane the launching claude's environment. With CLAUDE_CODE_CHILD_SESSION=1 and the
# launcher's CLAUDE_CODE_SESSION_ID the pane's claude runs as that session's child and writes no transcript.
# Drop that session identity so each pane starts like a session opened by hand; keep config such as CLAUDE_CONFIG_DIR.
gone=$(env | grep -oE '^(CLAUDECODE|CLAUDE_PID|CLAUDE_EFFORT|CLAUDE_CODE_(CHILD_[A-Z_]+|SESSION_[A-Z_]+|SESSION_ID|BRIDGE_[A-Z_]+|MESSAGING_[A-Z_]+|ENTRYPOINT|EXECPATH))=' | tr -d = | paste -sd' ' -)
# shellcheck disable=SC2086
[[ -z $gone ]] || unset $gone
# What this pane's claude starts with: cwd, home and config dir, version, every CLAUDE* variable left (secrets masked).
{ echo "$(date '+%F %T') $tag.$me env: cwd=$PWD HOME=$HOME USERPROFILE=$USERPROFILE CLAUDE_CONFIG_DIR=${CLAUDE_CONFIG_DIR-unset} $(claude --version 2>&1); dropped: ${gone:-none}"
  env | grep -E '^CLAUDE' | sed -E 's/^([^=]*(TOKEN|KEY|SECRET)[^=]*)=.*$/\1=***/; s/^/    /'; } >> "$log"
t0=$SECONDS
bash "$win/../start-role.sh" "$@" 2> >(tee -a "$log" >&2); rc=$?; tee_pid=$!
echo "$(date '+%F %T') $tag.$me exit $rc" >> "$log"
(( rc == 0 || SECONDS - t0 > 15 )) || { echo "start-role.sh failed ($rc); see $log. Closing in 30 s"; sleep 30; }
# A child that outlives claude (the tee above, an MCP server, a background shell) keeps the console, so the
# pane would stay open as a dead pane (11-21: five did, and later panes were split into those tabs).
kill "$tee_pid" 2>/dev/null
exit 0
