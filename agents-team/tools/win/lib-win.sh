#!/usr/bin/env bash
# Shared paths for the Windows Terminal team tools (Git Bash). Sourced, not run.
root="$(dirname "$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --path-format=absolute --git-common-dir)")"
win="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state="$root/.git/claude-locks/win-panes"
team_window=${TEAM_WINDOW:-agents-team}
mkdir -p "$state"

alive() { [[ -n $(powershell -NoProfile -Command "Get-Process -Id $1 -ErrorAction SilentlyContinue | % Id") ]]; }

# Drop state files whose pane wrapper is gone (a closed window, a crash).
prune() { local f; for f in "$state"/*; do [[ -f $f ]] || continue; alive "$(basename "$f" | cut -d. -f2)" || rm -f "$f"; done; }

# Windows pids of claude.exe under a wrapper's Windows pid. Win32 parent links break at msys exec; msys ps keeps them.
claude_under() {
  ps -l | awk -v w="$1" 'NR > 1 { pp[$1] = $2; wp[$1] = $4; cmd[$1] = $NF; if ($4 == w) top = $1 }
    END { for (p in pp) if (cmd[p] ~ /claude(\.exe)?$/) for (q = pp[p]; q > 1; q = pp[q]) if (q == top) { print wp[p]; break } }'
}
