#!/usr/bin/env bash
# Usage: park-identical-untracked.sh [<ref>=origin/main] [--dry-run]
#
# A merge or fast-forward aborts with "untracked working tree files would be overwritten" when this checkout
# holds untracked copies of files <ref> now tracks, e.g. files a generator, an editor or a build step wrote here that
# another session later committed. It aborts even when the copies are byte-identical.
#
# This moves each such untracked file whose content equals <ref>'s blob into
# $(git rev-parse --git-common-dir)/parked-untracked/<timestamp>/<path> (recoverable; nothing is deleted).
# Files that differ from <ref> are listed and left alone: those are a real question for the user.
set -euo pipefail
ref="${1:-origin/main}"; dry=0
[ "${2:-}" = "--dry-run" ] || [ "${1:-}" = "--dry-run" ] && dry=1
[ "$ref" = "--dry-run" ] && ref=origin/main
park="$(git rev-parse --path-format=absolute --git-common-dir)/parked-untracked/$(date '+%Y%m%d-%H%M%S')"
moved=0; differ=0
while IFS= read -r f; do
  [ -f "$f" ] || continue
  git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 && continue   # tracked here: not our case
  blob=$(git rev-parse "$ref:$f" 2>/dev/null) || continue
  if [ "$(git hash-object -- "$f")" = "$blob" ]; then
    echo "park (identical): $f"
    if [ $dry = 0 ]; then mkdir -p "$park/$(dirname "$f")"; mv -- "$f" "$park/$f"; fi
    moved=$((moved+1))
  else
    echo "DIFFERS, left alone (ask the user): $f"; differ=$((differ+1))
  fi
done < <(git diff --name-only --diff-filter=A HEAD "$ref")
echo "parked $moved, differing $differ$([ $dry = 1 ] && echo ' (dry run)')$([ $moved -gt 0 ] && [ $dry = 0 ] && echo " -> $park")"
