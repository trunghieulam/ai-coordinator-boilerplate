# Handoff

Each role replaces its own block in place when it stops (history lives in git). The Coordinator block stays ≤ 6 KB, every other block ≤ 3 KB of live state. Read only your block: `grep -n '^### ' docs/HANDOFF.md`, then that range.

## Current resume points

### Coordinator (team-coordinator, Mac)

**PAUSED 2026-12-01 18:20 after the running tickets finished (the user: "after the recent tasks are done, pause the whole team"). Autopilot off at the pause.**
- Merged today: #1 decision (ADR 0001, JSON Lines log), #3 `pomo start` (9b03e11, 14 passed), #4 terminal output spec (a1d77e0, docs), #5 `pomo log` (c3e9f20, 17 passed).
- Queue, in order:
  1. #6 apply the #4 output spec to `pomo start` (engineer, not started; brief to write: Writes `pomo/cli.py`, `pomo/render.py`).
  2. #7 `pomo stats --week` (engineer, not started; needs the ticket gate first).
  3. #8 README screenshots (designer, `designer/8-readme-shots` at 5e0b2d4; started at 17:40, too far from its GO to wait for, so paused mid-task: see the Designer block).
- Pending GOs: none.
- Live sessions: none (all panes closed at 18:15).
- Waiting on the user: "Is the end-of-session bell too loud?" Try `pomo start 1`. Recommendation: keep it, add `--quiet`. Issue #9.
- Autopilot decisions to confirm (veto-able): #5 stores the log in `~/.local/share/pomo` on Linux (XDG), see the comment on #5.

### Designer

**Resume point (2026-12-01 18:12, team-task-2026-12-01-designer-8-readme-shots): two of three screenshots done.**
- Branch `designer/8-readme-shots`, SHA 5e0b2d4; issue #8.
- Done: `docs/design/shots/start-colour.png`, `docs/design/shots/start-no-color.png` (both 1200 px wide).
- Next step: capture `pomo log` after three fake sessions (`POMO_LOG=$TMPDIR/demo.jsonl pomo start 0.02` three times), save as `docs/design/shots/log.png`, then the GO.
- Open questions for the user: none.
- External state: no browser tabs open; no locks held.

### Engineer

**Idle.** No ticket in flight; the coordinator starts a fresh task session for #6.
