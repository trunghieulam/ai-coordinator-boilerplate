---
name: running-on-autopilot
description: Use when the user tells the agents-team coordinator "autopilot", "auto-pilot on/off", "continue while I'm away" or "I'm going out", or when an autopilot heartbeat fires; covers what the coordinator decides alone, the heartbeat, and the report.
---

# Running on autopilot (coordinator)

The user is away for hours and wants progress, not questions. Autopilot is a switch: "autopilot on" starts it, "autopilot off" (or the user simply answering again) ends it.

## The split

| The coordinator decides, merges and dispatches | Stays the user's, collected for the report |
|---|---|
| Open questions and picks, on the recommendation in front of it (Architect calls, Designer choices, placement of work) | Money and accounts (paid tools, subscriptions, store or cloud accounts) |
| GO merges after evidence (`merging-a-go`) | Production publishing: deploys, releases, public pages |
| The next task for every idle worker, from HANDOFF and the issues | Messages and posts to people or communities |
| ROADMAP rows and issue closes, with evidence | Feel, taste and visual sign-offs that need the user's own eyes or hands |
| Small edits that unblock work | Remote deletes; anything the permission check blocks |

A decision that reverses something the user signed off goes to the user, even when a note recommends it.

## Steps

1. **Record the mode** in the HANDOFF Coordinator block ("AUTOPILOT since <time>, the user's words").
2. **Start the heartbeat**, a session-only cron at off-minutes, e.g. `CronCreate("17,47 * * * *")`. Its prompt: `bash agents-team/tools/team-status.sh` (fetch, panes, locks and worktrees in one call); look for lost GOs (a worktree at `pushed=yes` whose GO message never arrived) and stale locks; restart dead roles that have queued work; give idle roles their next task; keep the worker slots full; never touch the user's column; run `python3 agents-team/tools/session-size.py; python3 agents-team/tools/check-token-burn.py` in one command and `/compact` in place at RELOAD (never a new coordinator session); give a worker flagged NEW a fresh session. The cron dies with the session; after a reload, create it again.
   **Find silent workers** in the same heartbeat (macOS): `python3 agents-team/tools/mac/stuck-workers.py` flags STUCK a worker whose transcript hasn't grown for 20 minutes while it holds no GO. Look at that pane, then message or restart it; the script only reports. (Idea from cursor/plugins pstack, MIT.)
3. **Gate every ticket before it runs** (`dispatching-a-task-session`, "Ticket gate"): the grill's decisions are yours, on the recommendation, never a wait on the user.
4. **Log every decision where the team reads it**: an issue comment headed "Autopilot decision (veto-able)" with the options and the pick, plus the HANDOFF line. Specs and ADRs record their own decisions with a status like "accepted (autopilot, veto-able)".
5. **Keep the pipeline full**: when a slot frees, start the next independent issue as a task session, or a background Researcher for a question the user raised.
6. **Report when the user returns, asks, or says "autopilot off"**, in one message:
   - what merged, with the evidence;
   - what was decided on autopilot (veto-able), each with its issue;
   - what is running now;
   - the user's column: each item with the exact step to take (the command to run, the page to open, the thing to try).
   Then delete the heartbeat cron and replace "AUTOPILOT since …" in HANDOFF with "autopilot off <time>".

## When the user answers

Strike the item from "Waiting on the user" in the same turn. Record the user's own words on the issue and in the spec or ADR row it changes. Then route the answer to the worker it unblocks.
