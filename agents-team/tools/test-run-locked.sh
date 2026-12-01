#!/usr/bin/env bash
# Offline test for run-locked.sh, in a throwaway repo (never this repo's claude-locks/).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
git init -q -b main "$t/repo"; mkdir -p "$t/repo/tools"; cp "$here/run-locked.sh" "$t/repo/tools/"
rl="$t/repo/tools/run-locked.sh"; locks="$t/repo/.git/claude-locks"
fails=0
check() { if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1: got '$2', want '$3'"; fails=$((fails + 1)); fi; }

bash "$rl" gpu true; check "exit 0 passes through" "$?" 0
bash "$rl" gpu sh -c 'exit 7'; check "exit 7 passes through" "$?" 7
check "lock released after run" "$([ -e "$locks/gpu.d" ] && echo held || echo free)" free
check "log has take and free" "$(grep -c -E ' (take|free) ' "$locks/gpu.log")" 4
bash "$rl" 'bad/name' true 2>/dev/null; check "bad resource name" "$?" 2
bash "$rl" gpu 2>/dev/null; check "no command" "$?" 2

# Two runs on one resource never overlap: each writes start/end marks; the marks must not interleave.
bash "$rl" gpu sh -c "echo a-start >> '$t/marks'; sleep 2; echo a-end >> '$t/marks'" &
sleep 0.5
RUN_LOCKED_STEP=1 bash "$rl" gpu sh -c "echo b-start >> '$t/marks'; echo b-end >> '$t/marks'" 2>/dev/null
wait
check "runs are serialized" "$(paste -sd' ' "$t/marks")" "a-start a-end b-start b-end"

# A lock someone else holds: wait, give up with 75, and leave their lock in place.
mkdir "$locks/dev.d"; echo "4242 other session" > "$locks/dev.d/owner"
TEAM_LOCK_WAIT_MAX=2 RUN_LOCKED_STEP=1 bash "$rl" dev true 2>/dev/null; check "busy lock gives up with 75" "$?" 75
check "a foreign lock is never removed" "$(cat "$locks/dev.d/owner" 2>/dev/null)" "4242 other session"

# Interrupted: the lock is released.
bash "$rl" sig sleep 30 & p=$!
sleep 1; kill -TERM "$p" 2>/dev/null; wait "$p" 2>/dev/null
sleep 0.5
check "released after TERM" "$([ -e "$locks/sig.d" ] && echo held || echo free)" free

[ "$fails" = 0 ] && echo "run-locked tests passed" || echo "run-locked: $fails failed"
exit "$fails"
