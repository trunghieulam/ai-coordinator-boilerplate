#!/usr/bin/env bash
# Run one command while holding a shared-resource lock: wait for it, take it, run, always release it.
# Usage: bash agents-team/tools/run-locked.sh <resource> <command> [args...]
#   <resource>: a name such as gpu, device or emulator; the lock is claude-locks/<resource>.d
#   TEAM_LOCK_WAIT_MAX: seconds to wait before giving up with exit 75 (default 1800).
# Exit code: the command's own, or 75 when the lock stayed busy, or 2 on bad usage.
# Why: a hand-written "mkdir lock; run; rmdir lock" in a brief removed a sibling's lock when its own
# mkdir had failed, twice in one day of a real project. This script only removes a lock it created,
# and logs who held the resource and for how long (claude-locks/<resource>.log), which found
# four sessions starving one run for 30 minutes.
set -u
res="${1:-}"; shift 2>/dev/null || true
case "$res" in ''|*[!A-Za-z0-9_-]*) echo "usage: run-locked.sh <resource [A-Za-z0-9_-]> <command> [args...]" >&2; exit 2;; esac
[ "$#" -ge 1 ] || { echo "run-locked: no command" >&2; exit 2; }
# From the script's folder: the caller's cwd may be outside the repo (a scratchpad).
locks="$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir)/claude-locks"
mkdir -p "$locks" || exit 2
LOCK="$locks/$res.d"; LOG="$locks/$res.log"
WAIT_MAX="${TEAM_LOCK_WAIT_MAX:-1800}"
waited=0; step="${RUN_LOCKED_STEP:-5}"
until mkdir "$LOCK" 2>/dev/null; do
  if [ "$waited" -ge "$WAIT_MAX" ]; then
    echo "run-locked: $res still held after ${WAIT_MAX}s by: $(cat "$LOCK/owner" 2>/dev/null || echo '?'); not running" >&2
    echo "run-locked: if that owner is gone, remove $LOCK yourself" >&2
    exit 75
  fi
  [ $((waited % 60)) -eq 0 ] && echo "run-locked: waiting for $res (${waited}s), held by: $(cat "$LOCK/owner" 2>/dev/null)" >&2
  sleep "$step"; waited=$((waited + step))
done
echo "$$ $(date '+%Y-%m-%d %H:%M:%S') $(printf '%s ' "$@" | cut -c1-160)" > "$LOCK/owner"
start=$(date +%s)
echo "$(date '+%m-%d %H:%M:%S') take pid=$$ waited=${waited}s cwd=$PWD :: $(printf '%s ' "$@" | cut -c1-160)" >> "$LOG"
release() { rm -f "$LOCK/owner"; rmdir "$LOCK" 2>/dev/null; echo "$(date '+%m-%d %H:%M:%S') free pid=$$ held=$(( $(date +%s) - start ))s" >> "$LOG"; }
trap release EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$@"
