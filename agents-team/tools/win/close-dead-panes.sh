#!/usr/bin/env bash
# Usage: close-dead-panes.sh [--close]   (default: dry run, lists only)
# Finds Windows Terminal panes whose session has ended but whose pane stayed open (seen in practice: three panes
# stayed after their claude exited, two without any "exit" line in win-panes.log). Each pane has an
# OpenConsole.exe host under WindowsTerminal.exe; its shell or wrapper is a sibling under WindowsTerminal.exe
# created in the same second or two. A host with no sibling started within 3 s of it has nothing left in it.
# --close stops those hosts, which closes the panes. Logs every decision to claude-locks/win-panes.log.
set -uo pipefail
close=0; [[ ${1-} == --close ]] && close=1
log="$(git rev-parse --git-common-dir)/claude-locks/win-panes.log"
powershell -NoProfile -Command "
\$all = Get-CimInstance Win32_Process
foreach (\$wt in (\$all | ? { \$_.Name -eq 'WindowsTerminal.exe' })) {
  \$kids = \$all | ? { \$_.ParentProcessId -eq \$wt.ProcessId }
  \$hosts = \$kids | ? { \$_.Name -eq 'OpenConsole.exe' }
  \$procs = \$kids | ? { \$_.Name -ne 'OpenConsole.exe' }
  foreach (\$h in \$hosts) {
    \$mate = \$procs | ? { [math]::Abs((\$_.CreationDate - \$h.CreationDate).TotalSeconds) -le 3 }
    if (\$mate) { 'live {0} (started {1:HH:mm:ss}; holds {2})' -f \$h.ProcessId, \$h.CreationDate, ((\$mate | % { '' + \$_.ProcessId + ':' + \$_.Name }) -join ', ') }
    else { 'dead {0} (started {1:HH:mm:ss})' -f \$h.ProcessId, \$h.CreationDate }
  }
}" | tr -d '\r' | while read -r state pid rest; do
  echo "$state $pid $rest"
  if [[ $state == dead ]]; then
    echo "$(date '+%F %T') close-dead-panes: dead pane host $pid $rest$( ((close)) && echo '; closing')" >> "$log"
    ((close)) && taskkill //PID "$pid" //F > /dev/null && echo "  closed $pid"
  fi
done
