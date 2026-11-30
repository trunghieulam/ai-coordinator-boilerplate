#!/usr/bin/env bash
# merging-a-go steps 4-6: bash agents-team/tools/merge-go.sh <branch> <GO SHA> [--full] [--notes-done]
# Train: merge-go.sh --train <branch>:<SHA> <branch>:<SHA>... merges in order on one chain, one verify, one push.
# Exit 0 merged, 2 usage/branch moved/no test command, 3 conflict, 4 CHECK lines due, 5 red, 6 main moved,
#      7 push refused, 8 pushed, checkout not ff.
# Settings (agents-team/team.env, or the environment):
#   TEAM_TEST_CMD       the suite, run with bash -c in a verify worktree of the merge result; exit 0 = green.
#                       It sees TIER and FILES (from TEAM_AFFECTED_CMD) in its environment.
#   TEAM_SETUP_CMD      optional, run first in the verify worktree (e.g. "npm ci").
#   TEAM_AFFECTED_CMD   optional tier script, called as <cmd> <base> <head>. It prints "TIER <0-3>: <why>", for
#                       tiers 1-2 a "FILES=<list>" line, "NOTE: …" lines to show and "CHECK: …" lines that stop the
#                       merge (exit 4) until they are run and merge-go is called again with --notes-done.
#                       Without it: tier 0 when TEAM_CODE_PATHSPEC is unchanged, else tier 3 (the whole suite).
#   TEAM_CODE_PATHSPEC  what counts as code (git pathspecs, space-separated);
#                       default ". :(exclude)*.md :(exclude)docs :(exclude)agents-team :(exclude).claude".
#   TEAM_TEST_SUMMARY_RE  grep -E pattern for the suite's summary line, quoted in the result line.
# Test stubs: MERGE_GO_AFFECTED (tier script), MERGE_GO_SUITE (verify command run in the verify tree), MERGE_GO_LOGDIR.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
train=0; full=0; notes_done=0; pos=(); branches=(); shas=(); gol=()
usage() { echo "usage: merge-go.sh <branch> <GO SHA> [--full] [--notes-done] | --train <branch>:<SHA>... [--full] [--notes-done]" >&2; exit 2; }
for a in "$@"; do
  case "$a" in
    --full) full=1;; --notes-done) notes_done=1;; --train) train=1;; -*) usage;;
    *) pos+=("$a");;
  esac
done
if [ "$train" = 1 ]; then
  [ "${#pos[@]}" -ge 1 ] || usage
  for p in "${pos[@]}"; do
    case "$p" in *?:?*) ;; *) usage;; esac
    branches+=("${p%:*}"); shas+=("${p##*:}")
  done
else
  [ "${#pos[@]}" = 2 ] || usage
  branches=("${pos[0]}"); shas=("${pos[1]}")
fi
n=${#branches[@]}
common="$(git rev-parse --path-format=absolute --git-common-dir)" || exit 2
main="$(dirname "$common")"
cd "$main" || exit 2
# shellcheck disable=SC1091
[ -f agents-team/team.env ] && . agents-team/team.env
affected="${MERGE_GO_AFFECTED:-${TEAM_AFFECTED_CMD:-}}"
read -r -a codespec <<< "${TEAM_CODE_PATHSPEC:-. :(exclude)*.md :(exclude)docs :(exclude)agents-team :(exclude).claude}"
summary_re="${TEAM_TEST_SUMMARY_RE:-[0-9]+ (tests?|passed|failed)}"

git fetch -q --all --prune || { echo "merge-go: fetch failed" >&2; exit 2; }
i=0
while [ "$i" -lt "$n" ]; do
  branch="${branches[$i]}"; sha="${shas[$i]}"
  tip="$(git rev-parse -q --verify "origin/$branch^{commit}")" || { echo "merge-go: no origin/$branch" >&2; exit 2; }
  go="$(git rev-parse -q --verify "$sha^{commit}")" || { echo "merge-go: no commit $sha" >&2; exit 2; }
  [ "$tip" = "$go" ] || { echo "merge-go: origin/$branch is at $(git rev-parse --short "$tip"), not the GO SHA $sha" >&2; exit 2; }
  gol+=("$go"); i=$((i + 1))
done
base="$(git rev-parse origin/main)"
gos="$(git rev-parse --short "$go")"
logs="${MERGE_GO_LOGDIR:-${TMPDIR:-/tmp}/merge-go}/$gos"; [ "$train" = 1 ] && logs="$logs-train"
mkdir -p "$logs" || exit 2

c="$base"; kind=""; done_names=""; i=0
while [ "$i" -lt "$n" ]; do
  branch="${branches[$i]}"; go="${gol[$i]}"; gs="$(git rev-parse --short "$go")"
  echo "--- scope: origin/main...$branch"
  git diff --stat=100 "$base...$go" | tail -n 40
  issue="$(printf '%s' "$branch" | sed -nE 's#^([^/]*/)?([0-9]+)-.*#\2#p')"
  msg="Merge $branch"; [ -n "$issue" ] && msg="$msg (refs #$issue)"
  if git merge-base --is-ancestor "$c" "$go"; then
    k=ff; c="$go"
  else
    k=merge
    git merge-tree --write-tree --name-only "$c" "$go" > "$logs/merge-tree.out" 2>&1; mrc=$?
    if [ "$mrc" != 0 ]; then
      sed -n '2,30p' "$logs/merge-tree.out"
      if [ "$i" = 0 ]; then
        echo "merge-go: CONFLICT merging $branch $gs into main: no push; send it back to merge main"
      else
        echo "merge-go: CONFLICT merging $branch $gs onto the train: no push; mergeable alone: $done_names; send $branch back to merge main after they land"
      fi
      exit 3
    fi
    tree="$(sed -n 1p "$logs/merge-tree.out")"
    c="$(git commit-tree "$tree" -p "$c" -p "$go" -m "$msg")" || exit 3
  fi
  kind="${kind:+$kind+}$k"; done_names="${done_names:+$done_names, }$branch $gs"; i=$((i + 1))
done
cs="$(git rev-parse --short "$c")"
label="$branch $gos"; [ "$n" -gt 1 ] && label="train $done_names"

if [ -n "$affected" ]; then
  bash -c "$affected"' "$@"' tier "$base" "$c" > "$logs/tier.txt" 2>&1 || { echo "merge-go: tier script failed, see $logs/tier.txt"; exit 2; }
elif git diff --quiet "$base" "$c" -- "${codespec[@]}"; then
  echo "TIER 0: no code change" > "$logs/tier.txt"
else
  echo "TIER 3: code changed, no TEAM_AFFECTED_CMD: the whole suite" > "$logs/tier.txt"
fi
tier="$(sed -nE 's/^TIER ([0-9]+).*/\1/p' "$logs/tier.txt" | sed -n 1p)"; tier="${tier:-3}"
grep -E '^(NOTE|CHECK)' "$logs/tier.txt"
if [ "$notes_done" = 0 ] && grep -q '^CHECK' "$logs/tier.txt"; then
  echo "merge-go: run the CHECK lines above, then again with --notes-done (nothing pushed)"
  exit 4
fi

skip=""
if [ "$full" = 0 ]; then
  if [ "$tier" = 0 ]; then skip="skip: tier 0, no code change"
  elif [ "$n" = 1 ] && git diff --quiet "$go" "$c" -- "${codespec[@]}"; then skip="skip: code = GO SHA, cite the GO's suite count"
  fi
fi
v="$main/.claude/worktrees/verify-go-$cs"
result="$skip"
suite="${MERGE_GO_SUITE:-${TEAM_TEST_CMD:-}}"
if [ -z "$skip" ] && [ -z "$suite" ]; then
  echo "merge-go: code GO but no test command: set TEAM_TEST_CMD in agents-team/team.env (nothing pushed)"
  exit 2
fi
if [ -z "$skip" ]; then
  [ -e "$v" ] && git worktree remove --force "$v"
  git worktree add -q --detach "$v" "$c" > "$logs/worktree.log" 2>&1 || { echo "merge-go: verify tree failed, see $logs/worktree.log"; exit 5; }
  files=""
  if [ -n "$affected" ] && [ "$full" = 0 ] && [ "$tier" != 3 ]; then
    (cd "$v" && bash -c "$affected"' "$@"' tier "$base" "$c") > "$logs/tier-v.txt" 2>&1
    files="$(sed -n 's/^FILES=//p' "$logs/tier-v.txt")"
  fi
  [ "$full" = 1 ] && tier=3
  code=0
  if [ -z "${MERGE_GO_SUITE:-}" ] && [ -n "${TEAM_SETUP_CMD:-}" ]; then
    (cd "$v" && bash -c "$TEAM_SETUP_CMD") > "$logs/setup.log" 2>&1 || { code=setup; cp "$logs/setup.log" "$logs/tests.log"; }
  fi
  if [ "$code" = 0 ]; then
    (cd "$v" && TIER="$tier" FILES="$files" bash -c "$suite") > "$logs/tests.log" 2>&1; code=$?
  fi
  counts="$(grep -E "$summary_re" "$logs/tests.log" | tail -n 1 | sed -E 's/^[[:space:]]+//' | cut -c1-120)"
  if [ "$code" != 0 ]; then
    grep -E 'FAIL|Error|error' "$logs/tests.log" | sed -n 1,15p
    git worktree remove --force "$v"
    echo "merge-go: RED $label as $cs ($kind), tier $tier, ${counts:-no summary}, Exit code: ${code:-none}: no push; log $logs/tests.log"
    exit 5
  fi
  result="$counts"
fi

git fetch -q origin || exit 6
if [ "$(git rev-parse origin/main)" != "$base" ]; then
  [ -d "$v" ] && git worktree remove --force "$v"
  echo "merge-go: main moved since $(git rev-parse --short "$base"): no push; run again"
  exit 6
fi
git push origin "${c}:refs/heads/main" > "$logs/push.log" 2>&1; prc=$?
if [ "$prc" != 0 ]; then
  tail -n 5 "$logs/push.log"
  echo "merge-go: PUSH REFUSED for $cs (exit $prc): main unchanged, no worktree removed"
  exit 7
fi
git fetch -q origin

ffnote=""
if [ "$(git symbolic-ref -q --short HEAD)" != main ]; then
  ffnote="; main checkout is not on main, not fast-forwarded"
elif ! git merge -q --ff-only origin/main > "$logs/ff.log" 2>&1; then
  git diff --name-only | while IFS= read -r f; do
    [ "$(git hash-object "$f")" = "$(git rev-parse -q --verify "origin/main:$f")" ] && git add "$f"
  done
  git merge -q --ff-only origin/main >> "$logs/ff.log" 2>&1 || ffnote="; main checkout NOT fast-forwarded: local edits differ, ask the user ($logs/ff.log)"
fi

removed=0; dirs=()
for b in "${branches[@]}"; do
  dirs+=("$(git worktree list --porcelain | awk -v b="refs/heads/$b" '/^worktree /{p=substr($0,10)} $1=="branch" && $2==b {print p}')")
done
for d in "${dirs[@]}" "$v"; do
  [ -n "$d" ] && [ "$d" != "$main" ] && [ -d "$d" ] || continue
  if git worktree remove --force "$d"; then removed=$((removed + 1)); else ffnote="$ffnote; could not remove $d"; fi
done
echo "merge-go: $label -> main $cs ($kind), tier $tier, $result, pushed; removed $removed worktree(s)$ffnote"
[ -z "$ffnote" ] || exit 8
exit 0
