#!/bin/bash
# Removes finished task worktrees: branch merged into origin/main (or equal to its pushed copy),
# no tracked changes, no untracked files beyond TEAM_SCRATCH_UNTRACKED (a grep -E pattern of generated files
# that may be thrown away, default .agents/ and .DS_Store), and not a live pane's.
# Usage: bash agents-team/tools/clean-worktrees.sh [--dry-run]
cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" || exit 1
# shellcheck disable=SC1091
[[ -f agents-team/team.env ]] && source agents-team/team.env
prefix=${TEAM_PREFIX:-team}
scratch_re=${TEAM_SCRATCH_UNTRACKED:-(^|/)\.agents/|\.DS_Store$}
git fetch -q --all --prune
dry=0; [[ "${1:-}" == "--dry-run" ]] && dry=1
# Live panes name their worktree: a session name (<prefix>-task-<date>-<name>, <prefix>-<role>) or a folder argument.
live=" $(bash agents-team/tools/list-panes.sh 2>/dev/null | tr '\t' ' ' | tr ' ' '\n' | sed -E "s#.*/##; s/^${prefix}-task-([0-9]{4}-[0-9]{2}-[0-9]{2}-)?//; s/^${prefix}-//" | tr '\n' ' ') "
root="$(pwd)/.claude/work""trees/"
n=0; kept=0
while read -r p b; do
  [[ "$p" == ${root}* ]] || continue
  name=$(basename "$p")
  if [[ "$live" == *" $name "* ]]; then kept=$((kept+1)); continue; fi
  # A fresh branch sits at main's tip and looks merged; spare worktrees added in the last 12 h.
  if [[ -n $(find "$p/.git" -maxdepth 0 -mmin -720 2>/dev/null) ]]; then echo "keep (new): $name"; kept=$((kept+1)); continue; fi
  [[ $(git -C "$p" status --porcelain --untracked-files=no | wc -l) -eq 0 ]] || { kept=$((kept+1)); continue; }
  extra=$(git -C "$p" status --porcelain | grep '^??' | cut -c4- | grep -cvE "$scratch_re")
  [[ $extra -eq 0 ]] || { echo "keep (untracked files): $name"; kept=$((kept+1)); continue; }
  if [[ "$b" != DETACHED ]]; then
    br=${b#refs/heads/}
    git merge-base --is-ancestor "$br" origin/main 2>/dev/null || [[ "$(git rev-parse "$br")" == "$(git rev-parse "origin/$br" 2>/dev/null)" ]] || { echo "keep (unpushed): $name"; kept=$((kept+1)); continue; }
  fi
  if [[ $dry -eq 1 ]]; then echo "would remove: $name"; else git worktree remove --force "$p" && n=$((n+1)); fi
done < <(git worktree list --porcelain | awk '/^worktree /{p=$2} /^branch /{print p" "$2} /^detached/{print p" DETACHED"}')
git worktree prune
echo "removed $n, kept $kept; free: $(df -h . | tail -1 | awk '{print $4}')"
