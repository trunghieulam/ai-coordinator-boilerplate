#!/usr/bin/env bash
# Checks merge-go.sh on throwaway repos: fast-forward, real merge, conflict, red suite, refused push, trains.
# Never runs a real suite: MERGE_GO_AFFECTED and MERGE_GO_SUITE are stubs.
tools="$(cd "$(dirname "$0")" && pwd)"
T="$(mktemp -d)" || exit 1
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=nobody GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=nobody
printf 'echo "TIER 2: stub"\necho "FILES=test_a.py"\n' > "$T/aff.sh"
GREEN='echo "12 tests, 12 passed, 0 failed (5 ms)"'
RED='echo "FAIL test_a"; echo "12 tests, 11 passed, 1 failed (5 ms)"; exit 1'
fail=0
bad() { echo "FAIL $case: $*"; sed -n '1,40p' "$R/out"; fail=1; }

setup() {
  case="$1"; R="$T/$1"; M="$R/main"; W="$M/.claude/worktrees/7-x"
  git init -q --bare "$R/origin.git" && git -C "$R/origin.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$R/origin.git" "$M" 2>/dev/null && git -C "$M" symbolic-ref HEAD refs/heads/main
  echo .claude/ >> "$M/.git/info/exclude"
  mkdir -p "$M/src" && printf 'a\nb\nc\n' > "$M/src/a.py"
  git -C "$M" add -A && git -C "$M" commit -qm init && git -C "$M" push -q -u origin main
  git -C "$M" worktree add -q -b eng/7-x "$W" origin/main
}
branch_edit() {
  printf '%b' "$2" > "$W/src/$1"; git -C "$W" add -A && git -C "$W" commit -qm "branch $1"
  git -C "$W" push -q -u origin eng/7-x; SHA="$(git -C "$W" rev-parse HEAD)"
}
main_edit() { printf '%b' "$2" > "$M/src/$1"; git -C "$M" add -A && git -C "$M" commit -qm "main $1" && git -C "$M" push -q origin main; }
origin_main() { git -C "$R/origin.git" rev-parse main; }
run() {
  before="$(origin_main)"
  (cd "$M" && MERGE_GO_AFFECTED="$T/aff.sh" MERGE_GO_SUITE="$1" MERGE_GO_LOGDIR="$R/logs" \
    bash "$tools/merge-go.sh" eng/7-x "$SHA") > "$R/out" 2>&1
  rc=$?
}
branch2_edit() {
  W2="$M/.claude/worktrees/8-y"
  [ -d "$W2" ] || git -C "$M" worktree add -q -b eng/8-y "$W2" origin/main
  printf '%b' "$2" > "$W2/src/$1"; git -C "$W2" add -A && git -C "$W2" commit -qm "branch2 $1"
  git -C "$W2" push -q -u origin eng/8-y; SHA2="$(git -C "$W2" rev-parse HEAD)"
}
count_pushes() { printf '#!/bin/sh\necho push >> "%s"\n' "$R/pushes" > "$R/origin.git/hooks/post-receive"; chmod +x "$R/origin.git/hooks/post-receive"; }
lines() { if [ -f "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
run_train() {
  before="$(origin_main)"
  (cd "$M" && MERGE_GO_AFFECTED="$T/aff.sh" MERGE_GO_SUITE="echo run >> '$R/runs'; $1" MERGE_GO_LOGDIR="$R/logs" \
    bash "$tools/merge-go.sh" --train "eng/7-x:$SHA" "eng/8-y:$SHA2") > "$R/out" 2>&1
  rc=$?
}
verify_trees() { /bin/ls -d "$M"/.claude/worktrees/verify-* 2>/dev/null | wc -l | tr -d ' '; }

setup ff; branch_edit b.py 'x\n'
run 'exit 9'
[ "$rc" = 0 ] || bad "exit $rc"
[ "$(origin_main)" = "$SHA" ] || bad "main is not the GO SHA"
[ "$(git -C "$M" rev-parse HEAD)" = "$SHA" ] || bad "main checkout not fast-forwarded"
[ ! -d "$W" ] || bad "task worktree kept"
grep -q '^merge-go: .*(ff).*skip' "$R/out" || bad "no ff/skip summary"

setup merge; branch_edit b.py 'x\n'; main_edit m.py 'y\n'
run "$GREEN"
[ "$rc" = 0 ] || bad "exit $rc"
set -- $(git -C "$R/origin.git" rev-list --parents -n 1 main)
[ "$#" = 3 ] && [ "$2" = "$before" ] && [ "$3" = "$SHA" ] || bad "main is not a merge of main and the GO"
[ "$(git -C "$M" rev-parse HEAD)" = "$(origin_main)" ] || bad "main checkout not fast-forwarded"
[ ! -d "$W" ] || bad "task worktree kept"
[ "$(verify_trees)" = 0 ] || bad "verify tree kept"
grep -q '^merge-go: .*(merge), tier 2, 12 tests, 12 passed, 0 failed' "$R/out" || bad "no merge summary"

setup conflict; branch_edit a.py 'a\nB\nc\n'; main_edit a.py 'a\nM\nc\n'
run "$GREEN"
[ "$rc" != 0 ] || bad "exit 0 on a conflict"
[ "$(origin_main)" = "$before" ] || bad "pushed a conflict"
[ -d "$W" ] || bad "task worktree removed"
grep -q 'src/a.py' "$R/out" || bad "conflicted file not named"

setup red; branch_edit b.py 'x\n'; main_edit m.py 'y\n'
run "$RED"
[ "$rc" != 0 ] || bad "exit 0 on a red suite"
[ "$(origin_main)" = "$before" ] || bad "pushed a red merge"
[ -d "$W" ] || bad "task worktree removed"
grep -q 'FAIL test_a' "$R/out" || bad "failing test not named"

setup refused; branch_edit b.py 'x\n'; main_edit m.py 'y\n'
printf '#!/bin/sh\necho "refused by hook" >&2\nexit 1\n' > "$R/origin.git/hooks/pre-receive"
chmod +x "$R/origin.git/hooks/pre-receive"
run "$GREEN"
[ "$rc" != 0 ] || bad "exit 0 on a refused push"
[ "$(origin_main)" = "$before" ] || bad "main moved"
[ -d "$W" ] || bad "task worktree removed"
[ "$(verify_trees)" = 1 ] || bad "verify tree removed"

setup train; branch_edit b.py 'x\n'; branch2_edit c.py 'z\n'; main_edit m.py 'y\n'; count_pushes
run_train "$GREEN"
[ "$rc" = 0 ] || bad "exit $rc"
[ "$(lines "$R/runs")" = 1 ] || bad "suite ran $(lines "$R/runs") times, not once"
[ "$(lines "$R/pushes")" = 1 ] || bad "pushed $(lines "$R/pushes") times, not once"
set -- $(git -C "$R/origin.git" rev-list --parents -n 1 main)
[ "$#" = 3 ] && [ "$3" = "$SHA2" ] || bad "main tip is not a merge of the 2nd GO"
set -- $(git -C "$R/origin.git" rev-list --parents -n 1 "$2")
[ "$#" = 3 ] && [ "$2" = "$before" ] && [ "$3" = "$SHA" ] || bad "chain does not start with main + the 1st GO"
[ "$(git -C "$M" rev-parse HEAD)" = "$(origin_main)" ] || bad "main checkout not fast-forwarded"
[ ! -d "$W" ] && [ ! -d "$W2" ] || bad "task worktree kept"
[ "$(verify_trees)" = 0 ] || bad "verify tree kept"
grep -q '^merge-go: train eng/7-x .*, eng/8-y .* (merge+merge), tier 2, 12 tests, 12 passed, 0 failed.*, pushed; removed 3' "$R/out" || bad "no train summary"

setup train-conflict; branch_edit a.py 'a\nB\nc\n'; branch2_edit a.py 'a\nY\nc\n'; count_pushes
run_train "$GREEN"
[ "$rc" = 3 ] || bad "exit $rc, not 3"
[ "$(origin_main)" = "$before" ] && [ "$(lines "$R/pushes")" = 0 ] || bad "pushed a conflicted train"
[ "$(lines "$R/runs")" = 0 ] || bad "suite ran on a conflict"
[ -d "$W" ] && [ -d "$W2" ] || bad "task worktree removed"
grep -q 'CONFLICT merging eng/8-y .*mergeable alone: eng/7-x' "$R/out" || bad "1st not reported mergeable alone"

setup train-red; branch_edit b.py 'x\n'; branch2_edit c.py 'z\n'; main_edit m.py 'y\n'; count_pushes
run_train "$RED"
[ "$rc" = 5 ] || bad "exit $rc, not 5"
[ "$(origin_main)" = "$before" ] && [ "$(lines "$R/pushes")" = 0 ] || bad "pushed a red train"
[ "$(lines "$R/runs")" = 1 ] || bad "suite ran $(lines "$R/runs") times, not once"
[ -d "$W" ] && [ -d "$W2" ] || bad "task worktree removed"
grep -q '^merge-go: RED train eng/7-x' "$R/out" || bad "no train RED line"

# No tier script and no stub suite: the built-in tiers and the TEAM_TEST_CMD guard.
run_plain() {
  before="$(origin_main)"
  (cd "$M" && env -u TEAM_TEST_CMD -u TEAM_AFFECTED_CMD -u TEAM_SETUP_CMD MERGE_GO_LOGDIR="$R/logs" \
    bash "$tools/merge-go.sh" eng/7-x "$SHA") > "$R/out" 2>&1
  rc=$?
}
setup docs-only; mkdir -p "$W/docs"; echo note > "$W/docs/n.md"
git -C "$W" add -A && git -C "$W" commit -qm docs && git -C "$W" push -q -u origin eng/7-x; SHA="$(git -C "$W" rev-parse HEAD)"
main_edit m.py 'y\n'
run_plain
[ "$rc" = 0 ] || bad "exit $rc"
grep -q '^merge-go: .*tier 0, skip: tier 0, no code change, pushed' "$R/out" || bad "docs-only GO not merged as tier 0"

setup no-test-cmd; branch_edit b.py 'x\n'; main_edit m.py 'y\n'
run_plain
[ "$rc" = 2 ] || bad "exit $rc, not 2"
[ "$(origin_main)" = "$before" ] || bad "pushed a code GO with no suite"
grep -q 'set TEAM_TEST_CMD' "$R/out" || bad "no TEAM_TEST_CMD hint"

[ -n "${SHOW:-}" ] && grep '^merge-go:' "$T"/*/out
[ "$fail" = 0 ] && echo "merge-go tests passed (10 cases)"; exit "$fail"
