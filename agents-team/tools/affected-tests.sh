#!/usr/bin/env bash
# Example tier script for TEAM_AFFECTED_CMD: which tests a merge or a GO needs.
#   bash agents-team/tools/affected-tests.sh [<base> [<head>]]   (default origin/main HEAD)
# Prints "TIER <n>: <why>", for tiers 1-2 a "FILES=<space-separated test paths>" line, and "NOTE: ..." lines.
# merge-go.sh passes TIER and FILES to TEAM_TEST_CMD, e.g. TEAM_TEST_CMD='python -m pytest -q ${FILES:-}'
# (an empty FILES runs the whole suite). Test paths must not contain spaces.
#   Tier 0  nothing in TEAM_CODE_PATHSPEC changed: no suite.
#   Tier 1  only test files changed: those tests.
#   Tier 2  code changed: changed tests + tests whose text names a changed file's stem (>= 4 chars, whole word)
#           + TEAM_GUARD_TESTS.
#   Tier 3  the whole suite: a TEAM_FULL_SUITE_PATHS match, no test names the changed code, or more than
#           TEAM_AFFECTED_MAX (150) test files. Also run --full after a red run and every ~5 merges, whatever this says.
# Settings (agents-team/team.env or the environment):
#   TEAM_CODE_PATHSPEC     what counts as code (same default as merge-go.sh)
#   TEAM_TEST_DIRS         where tests live (default "tests test")
#   TEAM_TEST_NAMES        test file name globs (default "test_* *_test.* *.test.* *.spec.*")
#   TEAM_FULL_SUITE_PATHS  globs that always mean tier 3 (shared core, test framework, build config),
#                          e.g. "src/core/* tests/conftest.py pyproject.toml package.json"
#   TEAM_GUARD_TESTS       repo-wide tests that run with every tier 1-2 list (in a real project, tier-2
#                          GOs that skipped two such scans turned main red)
# Test files are read at <head> with git (no checkout needed). Runs on macOS /bin/bash 3.2.
set -o pipefail
base="${1:-origin/main}"; head="${2:-HEAD}"
root="$(git rev-parse --show-toplevel)" || exit 1
cd "$root" || exit 1
# shellcheck disable=SC1091
[ -f agents-team/team.env ] && . agents-team/team.env
mb="$(git merge-base "$base" "$head")" || { echo "no merge base for $base $head" >&2; exit 2; }
read -r -a codespec <<< "${TEAM_CODE_PATHSPEC:-. :(exclude)*.md :(exclude)docs :(exclude)agents-team :(exclude).claude}"
dirs="${TEAM_TEST_DIRS:-tests test}"
names="${TEAM_TEST_NAMES:-test_* *_test.* *.test.* *.spec.*}"
max="${TEAM_AFFECTED_MAX:-150}"
W="$(mktemp -d)" || exit 1
trap 'rm -rf "$W"' EXIT

is_test() {  # is_test <path>: under a test dir and named like a test
  local d n b; b="${1##*/}"
  for d in $dirs; do
    case "$1" in "$d"/*|*/"$d"/*)
      for n in $names; do
        # shellcheck disable=SC2254
        case "$b" in $n) return 0;; esac
      done;;
    esac
  done
  return 1
}

git diff --name-only "$mb" "$head" -- "${codespec[@]}" > "$W/code"
n_code=$(wc -l < "$W/code" | tr -d ' ')
tier=0; why="no code change"
: > "$W/pick"; : > "$W/src"
while IFS= read -r f; do
  [ -n "$f" ] || continue
  for g in ${TEAM_FULL_SUITE_PATHS:-}; do
    # shellcheck disable=SC2254
    case "$f" in $g) tier=3; why="touches $f (TEAM_FULL_SUITE_PATHS)";; esac
  done
  if is_test "$f"; then
    git cat-file -e "$head:$f" 2>/dev/null && echo "$f" >> "$W/pick"
  else
    echo "$f" >> "$W/src"
  fi
done < "$W/code"

if [ "$tier" != 3 ] && [ "$n_code" -gt 0 ]; then
  if [ -s "$W/src" ]; then
    tier=2; why="$(wc -l < "$W/src" | tr -d ' ') code file(s)"
    while IFS= read -r f; do
      b="${f##*/}"; stem="${b%%.*}"
      [ "${#stem}" -ge 4 ] && echo "$stem"
    done < "$W/src" | sort -u > "$W/terms"
    # Test files at <head> that name a changed stem.
    set -f
    git ls-tree -r --name-only "$head" -- $dirs 2>/dev/null > "$W/alltests.raw"
    set +f
    while IFS= read -r f; do is_test "$f" && echo "$f"; done < "$W/alltests.raw" > "$W/alltests"
    if [ -s "$W/terms" ] && [ -s "$W/alltests" ]; then
      tr '\n' '\0' < "$W/alltests" | xargs -0 git grep -lwF -f "$W/terms" "$head" -- 2>/dev/null \
        | sed "s#^$head:##" >> "$W/pick"
    fi
    sort -u "$W/pick" > "$W/pick.u"
    if [ ! -s "$W/pick.u" ]; then tier=3; why="no test names the changed code ($why)"; fi
  else
    tier=1; why="only test files changed"
  fi
  if [ "$tier" != 3 ]; then
    for g in ${TEAM_GUARD_TESTS:-}; do echo "$g" >> "$W/pick"; done
    sort -u "$W/pick" | sed '/^$/d' > "$W/files"
    n_files=$(wc -l < "$W/files" | tr -d ' ')
    [ "$n_files" -gt "$max" ] && { tier=3; why="$n_files affected test files (> $max)"; }
  fi
fi

echo "TIER $tier: $why ($(git rev-parse --short "$mb")..$(git rev-parse --short "$head"), $n_code code file(s) changed)"
case "$tier" in
  1|2) echo "FILES=$(paste -sd' ' "$W/files")";;
esac
exit 0
