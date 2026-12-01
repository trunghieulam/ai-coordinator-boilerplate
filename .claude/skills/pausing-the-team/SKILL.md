---
name: pausing-the-team
description: Use when the user asks to pause, stop, park or wrap up the agents team (or one role), when usage limits are near, at the end of the day, or when a worker receives "pause" from the coordinator. Leaves HANDOFF resume points so brand-new sessions can continue.
---

# Pausing the team safely

Goal: every session can be closed now, and a brand-new session can continue exactly where it stopped using only git and `docs/HANDOFF.md`.

## Coordinator steps

0. **Stop dispatching, then drain if asked.** If autopilot is on, delete its heartbeat cron (CronDelete) and keep its report for step 6. Start no new tickets from here on. If the user said to pause *after the current tasks are done*, wait for the GOs of the tickets in flight and merge them with `merging-a-go` (act on each as it arrives) before step 1. A ticket nowhere near its GO (just started, or more than ~30 minutes left by its own estimate) is not waited on: it gets the pause below, and the report says so.
1. **Announce.** `bash agents-team/tools/list-panes.sh` plus ListAgents. Send each live worker one message: `pause: checkpoint, commit+push your branch, replace your HANDOFF block on your branch, reply "paused <branch> <sha>", then stop.`
2. **Wait for the replies**, acting on each as it arrives (no polling loops). For a worker that doesn't answer after a reasonable wait, read its branch (`git fetch -q && git log -3 origin/<branch>`) and its worktree status (`git -C .claude/worktrees/<role> status --short`) and record what you see. Never commit inside another role's worktree yourself; record "uncommitted changes in <worktree>" instead.
3. **Close the panes** of sessions that replied: `bash agents-team/tools/close-pane.sh <key>` (never your own). On Windows, then run `bash agents-team/tools/win/close-dead-panes.sh` (a dry run) and `--close` if it lists a `dead` host: a pane can stay open after its session ends, and `list-panes.sh` shows only live sessions.
4. **Pull the workers' resume points into main.** For each paused branch, copy its HANDOFF block into main's HANDOFF (or merge the branch if it is a docs-only GO). Main's HANDOFF must hold every role's latest block.
5. **Write the Coordinator block last** (`resume-coordinator`, "Before you stop"): `PAUSED <date time>`, each role's branch, SHA, next step and issue, pending GOs, open user questions, external state. Commit on main and push.
6. **Release the locks** you hold in `claude-locks/` (keep `coordinator.lock`; the next coordinator overwrites it). Tell the user in one message: what merged, what was decided on autopilot (if it was on), paused, what each role will do on resume, and how to resume: `bash agents-team/tools/start-role.sh coordinator` in the main checkout (or `/resume-coordinator` in a fresh `claude` session there). The session can then exit.

## Worker steps (on "pause")

1. Finish the current atomic step or stop at a safe point; start nothing new.
2. `git diff --stat HEAD`; stage only your task's files; commit (`wip: <what>` is fine) on your branch; `git push -u origin <branch>`.
3. Replace your block under "Current resume points" in `docs/HANDOFF.md` on your branch (in place, never stacked):
   - **Resume point (<date time>, <session name>): <one-line state>**
   - Branch and SHA; issue(s) in flight.
   - Done so far (with file paths or links).
   - **Next step**: the exact first action for a fresh session.
   - Open questions for the user, each with your recommendation.
   - External state: links to hosted pages or designs and which parts are done, scratchpad files worth keeping (move them into the repo first), locks you hold (release them).
4. Commit and push that, send the coordinator `paused <branch> <sha>`, and stop. Close any browser tabs you opened.

## Common mistakes

- **Work that lives only in a scratchpad or a browser tab.** Scratchpads aren't shared and tabs die: put what matters in the repo or the HANDOFF block before you stop.
- **Stacking a new dated paragraph** instead of replacing your block: history lives in git.
- **Pausing without pushing.** A fresh session in another worktree can't see unpushed commits.
