---
name: merging-a-go
description: Use when you are the agents-team coordinator and a teammate sends a GO (a finished, pushed branch to merge to main), when several GOs arrive together, or when a merge "had no conflicts" but may not build.
---

# Merging a GO (coordinator)

Only the coordinator moves main. A GO is merged only after its evidence is looked at, onto a main that still builds.

## Steps

1. **Read the GO**: branch, SHA, changed files, issue, checks run and not run. `git fetch -q --all --prune`.
2. **Scope check** with three dots (only the branch's own changes): `git diff --stat origin/main...origin/<branch>`. A docs GO touches only its owner's paths; a code GO only what it claims. Files outside the owner's area: ask why before merging.
3. **Look at the evidence.** Read the changed docs; for images, `git show origin/<branch>:<path>.png > <scratchpad>/x.png` and Read it once.
   **Spec check (code GOs):** run the Spec axis of `mattpocock-skills:code-review` (one sub-agent: `git diff origin/main...origin/<branch>` against the issue's acceptance criteria). An unmet criterion bounces the GO; a gap outside the criteria becomes a follow-up ticket. Docs-only GOs: check the criteria yourself.
4. **Merge, verify, push: `bash agents-team/tools/merge-go.sh <branch> <GO SHA>`**, from the main checkout, in the background for a code GO. It fetches, prints the three-dot scope stat, builds the merge commit `C` (a fast-forward when it can, else `git merge-tree --write-tree` + `git commit-tree`, so your checkout is never mid-merge), picks a tier, runs `TEAM_TEST_CMD` on `C` in a `verify-go-*` worktree (logs in `$TMPDIR/merge-go/<GO SHA>/`), pushes `C:refs/heads/main` only on green and only if main has not moved, fast-forwards the main checkout, removes the task and verify worktrees, and prints one line:
   `merge-go: <branch> <GO> -> main <C> (ff|merge), tier <n>, <suite summary | skip: why>, pushed; removed <k> worktree(s)`
   Exit codes: 2 usage, branch moved past the GO SHA, or no `TEAM_TEST_CMD` for a code GO; 3 conflict (send the branch back to merge main); 4 CHECK lines due (run them, then again with `--notes-done`); 5 red (read the log it names); 6 main moved (run again); 7 push refused; 8 pushed but the main checkout did not fast-forward (the user changed a file: ask, never discard it). On 2-7 nothing is pushed; on 7 no worktree is removed either.
   - **Train (GOs that arrive together):** `merge-go.sh --train <branch>:<SHA> <branch>:<SHA>…` merges them in order on one chain, runs the suite once on the tip and pushes only on green; a conflict at branch k exits 3 before any push and names the earlier ones as mergeable alone.
   - **Tiers:** with no `TEAM_AFFECTED_CMD`, a merge that changes nothing in `TEAM_CODE_PATHSPEC` is tier 0 (no suite) and anything else is tier 3 (the whole suite). A project tier script can narrow that (it prints `TIER n`, `FILES=…`, `NOTE:` and `CHECK:` lines).
   - **Skip:** the suite is skipped on tier 0, or when the code in `C` equals the GO SHA's (main's newer commits touched no code). Then cite the GO's own suite count; a GO that quotes none, or whose last full run was red, gets `--full`.
   - **`--full`** runs the whole suite whatever the tier: after a red run, every ~5 merges, before a release.
   - **Why the verify:** two GOs that each pass alone can still break together (in a real project two branches each added the same helper to one file; main failed to build for 20 minutes). "No conflicts" is not "builds".
   - **By hand** (the script can't run): never pipe the push, `git push origin "${C}:refs/heads/main"`, and chain anything after it on its own exit code.
5. **Hot files and batches.** GOs that edit the same big file share a lane: merge them one at a time, as they arrive. If one conflicts while another is queued, start one merge-train task session (merge in order, resolve, one suite, one GO); never resolve a conflict in a verify tree. GOs that arrive together: `--train`, or run the script on each in turn, never two at once (the second sees main moved). A red test the GO named as a suspected flake gets a flake ticket, not a bounce; never ask a worker for repeated A/B suite runs.
6. **Clean up the same turn.** The script removed the task and verify worktrees; close the task's pane, and once a day or every ~10 merges run `bash agents-team/tools/clean-worktrees.sh` (it skips live panes, unpushed branches and real untracked files). In a real project 339 finished worktrees once filled the disk. After a red run or a refused push, remove what the script left once you are done with it.
   **On Windows, two removal failures:**
   - **"Permission denied":** a shell's cwd is still in the tree. `cd` to the repo root first, then remove it again.
   - **"Filename too long":** git has dropped the registration but left the folder. Remove it with the quoting exactly as here, single quotes outside and double quotes around the `\?\` path:

     ```bash
     cmd //c 'rd /s /q "\?\C:\path\to\repo\.claude\worktrees\<dir>"'; git worktree prune
     ```

     Other forms fail: a double-quoted bash string around the `\?\` path ("The filename, directory name, or volume label syntax is incorrect") and PowerShell `Remove-Item -LiteralPath '\?\…'` (DriveNotFound).
7. **Follow-ups:** close the issue with an evidence comment (merge SHA, the suite count on merged main, what was not run, what the user still has to check), add the evidence to the ROADMAP row, update your HANDOFF block, and send the owner "merged, next …" with its next task in the same message.

## Common mistakes

| Mistake | Fix |
|---|---|
| Two dots in the scope diff | Shows main's newer commits as the branch's; use three dots |
| Merging a worker's HANDOFF-only change over a newer Coordinator block | After the merge, check the Coordinator block is still there |
| Moving main right after a GO while the worker is still rebasing | Batch your own docs commits |
| `git stash` around a fast-forward | Stashes are shared by every worktree; commit your own edits instead |
| A worker can't force-push after a rebase | Its rebased work arrives on a new branch name, or as a local ref (worktrees share refs): merge that ref. Pushing for it would launder its denied permission |
| A spike GO (code + note) | Cherry-pick only the note commit it names; the spike code stays on its branch as the record |
| `git push … \| tail -1 && gh issue close …` | The pipe hides a refused push, so the issue closed with nothing on main. Never pipe the push; chain the close on its own exit code |
| A GO addressed to an old coordinator name | It never arrived. After any reload, update `coordinator.lock` and tell every live worker the new name |
