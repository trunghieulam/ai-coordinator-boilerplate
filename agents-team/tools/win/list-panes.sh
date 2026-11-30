#!/usr/bin/env bash
# Usage: list-panes.sh   Prints each live team pane: key (T<n>.<winpid>), claude pid, role. ListAgents shows idle or busy.
source "$(dirname "$0")/lib-win.sh"
prune
for f in "$state"/*; do
  [[ -f $f ]] || continue
  k=$(basename "$f")
  printf '%s\tclaude=%s\t%s\n' "$k" "$(claude_under "${k#*.}" | tr -d '\r' | paste -sd, -)" "$(cat "$f")"
done
