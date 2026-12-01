#!/usr/bin/env bash
# One-call team status for a coordinator heartbeat or a GO check, about 15 lines:
# main's head, live panes, area locks with their age, and each worktree's branch, head,
# commits ahead of origin/main, whether origin has that head, and its dirty file count.
# Usage: bash agents-team/tools/team-status.sh [--no-fetch]
# Why: one call instead of four or five (fetch, list-panes, ls locks, a git loop per worktree);
# each separate call re-reads the coordinator's whole context.
set -u
root="$(dirname "$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir)")"
cd "$root" || exit 1
[ "${1:-}" = --no-fetch ] || git fetch -q --all --prune 2>/dev/null
echo "main $(git log --oneline -1 origin/main | cut -c1-90)"

echo "-- panes"
bash agents-team/tools/list-panes.sh 2>/dev/null | cut -c1-120

echo "-- locks (age)"
locks="$(git rev-parse --path-format=absolute --git-common-dir)/claude-locks"
now=$(date +%s)
mtime() { date -r "$1" +%s 2>/dev/null || stat -c %Y "$1" 2>/dev/null || echo "$now"; }
for f in "$locks"/*.lock "$locks"/*.d; do
  [ -e "$f" ] || continue
  age=$(( (now - $(mtime "$f")) / 60 ))
  if [ -d "$f" ]; then who="$(head -c 80 "$f/owner" 2>/dev/null)"; else who="$(head -c 80 "$f")"; fi
  echo "$(basename "$f"): $(printf '%s' "$who" | tr '\n' ' ') (${age} min)"
done

echo "-- worktrees (branch head ahead-of-main pushed dirty)"
git worktree list --porcelain | awk '/^worktree /{sub(/^worktree /, ""); p=$0} /^branch /{print $2 "\t" p}' |
while IFS="$(printf '\t')" read -r ref path; do
  b=${ref#refs/heads/}
  [ "$b" = main ] && continue
  head=$(git -C "$path" rev-parse --short HEAD 2>/dev/null) || continue
  ahead=$(git rev-list --count "origin/main..$b" 2>/dev/null)
  if [ "$(git rev-parse -q --verify "origin/$b" 2>/dev/null)" = "$(git -C "$path" rev-parse HEAD)" ]; then pushed=yes; else pushed=no; fi
  dirty=$(git -C "$path" status --porcelain 2>/dev/null | wc -l | tr -d ' ')
  echo "$b $head +${ahead:-?} pushed=$pushed dirty=$dirty"
done
