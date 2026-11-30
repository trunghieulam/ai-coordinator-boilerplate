#!/usr/bin/env bash
# Usage: close-pane.sh <T<n>.<winpid> | claude-pid> […]   (list-panes.sh prints both)
# Ends a team session started by start-in-tab.sh; its pane then closes itself. Typing /exit into another
# pane is blocked on this host, so the session's claude.exe is stopped instead (with its process tree): only close idle sessions
# that have already written their HANDOFF resume point (transcripts stay on disk).
set -euo pipefail
(( $# )) || { echo "usage: close-pane.sh <T<n>.<winpid>|claude-pid> […]" >&2; exit 2; }
source "$(dirname "$0")/lib-win.sh"
prune
mine=$(powershell -NoProfile -Command "\$p = Get-CimInstance Win32_Process -Filter 'ProcessId=$(cat /proc/$$/winpid)'
while (\$p) { if (\$p.Name -eq 'claude.exe') { \$p.ProcessId }; \$p = Get-CimInstance Win32_Process -Filter \"ProcessId=\$(\$p.ParentProcessId)\" }")

for want in "$@"; do
  key=""
  for f in "$state"/*; do
    [[ -f $f ]] || continue
    k=$(basename "$f")
    if [[ $k == "$want" ]] || claude_under "${k#*.}" | tr -d '\r' | grep -qx "$want"; then key=$k; break; fi
  done
  [[ -n $key ]] || { echo "$want: not a team pane started by start-in-tab.sh; skipped"; continue; }
  pids=$(claude_under "${key#*.}" | tr -d '\r')
  [[ -n $pids ]] || { echo "$key: no claude.exe running; the pane closes when its wrapper ends"; continue; }
  if grep -qxF -f <(echo "$mine") <<< "$pids"; then echo "$key: that is this session; skipped"; continue; fi
  since=$(date -r "$state/$key" "+%Y-%m-%d %H:%M:%S")
  for p in $pids; do taskkill //T //F //PID "$p" > /dev/null; done   # /T: its children too, or they hold the pane open
  for _ in $(seq 30); do [[ -f $state/$key ]] || break; sleep 1; done
  [[ -f $state/$key ]] && echo "$key: claude stopped, pane still open" || echo "$key ($(echo $pids)): exited"
  # Background commands whose shell died before claude stopped are outside its tree, and any of them keeps
  # the pane open. List the orphans started since this pane began; stop the ones that are this session's.
  powershell -NoProfile -Command "\$t=[datetime]'$since'; \$all=Get-CimInstance Win32_Process; \$ids=@{}; \$all | % { \$ids[[int]\$_.ProcessId]=1 }
    \$all | ? { -not \$ids.ContainsKey([int]\$_.ParentProcessId) -and \$_.CreationDate -ge \$t -and \$_.CreationDate -lt (Get-Date).AddSeconds(-2) -and \$_.Name -ne 'bash.exe' } | % { '  orphan (may hold the pane open): {0} {1}' -f \$_.ProcessId, ((\$_.CommandLine+'') -replace '\s+',' ') }" | cut -c1-200
done
