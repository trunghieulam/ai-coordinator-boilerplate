---
name: restarting-the-agents-team
description: Use when starting or restarting standing team roles (architect, designer, engineer, …) in iTerm2 panes on macOS or Windows Terminal panes on Windows, after a pause, a reboot or a usage limit, when a role starts for the first time, or when start-in-tab.sh fails or leaves an unexpected pane.
---

# Restarting the agents team

Every role runs as its own top-level Claude Code session in a visible terminal pane, not as a sub-agent inside the coordinator. That is the point of the setup:
- **You can watch and steer each one.** Click into a pane to see what the Engineer is doing, answer it, or stop it, without going through the coordinator.
- **Each session has its own context window and its own compaction.** A long engineering ticket never fills the coordinator's context, whereas a sub-agent's work comes back into it.
- **Sessions talk through SendMessage/ListAgents**, so a role can block on a question, get an answer, and keep its state.
- **A pane survives the coordinator.** If the coordinator compacts or restarts, the workers keep going and report to the new name.

Sessions don't survive a pause or a reboot, and HANDOFF can lag the branches. Restart only roles with queued work, and brief each from the actual branch state. `resume-coordinator` owns the coordinator takeover; this skill only places worker sessions.

## Steps

1. **Be the coordinator first.** If you are not, run `resume-coordinator`.
2. **Find the work.** `git fetch -q --all --prune`; for each role branch `git log --oneline origin/main..origin/<branch>`, and read the role's HANDOFF block on its branch (`git show origin/<branch>:docs/HANDOFF.md`) as well as on main.
3. **Make sure the worktree exists and is on the right branch.**
   - New: `git worktree add .claude/worktrees/<role> -b <role>/<issue>-<slug> origin/main`.
   - Existing: `git -C .claude/worktrees/<role> status --short --branch`. Never discard uncommitted changes there; if there are any, the restarted role commits them first.
   - Resuming a pushed branch in a fresh worktree: `git worktree add .claude/worktrees/<role> <branch>`.
4. **Look at the panes.** `bash agents-team/tools/list-panes.sh`. Don't start a role that is already live.
5. **Start the role:** `bash agents-team/tools/start-in-tab.sh <role>` (one simple command per call; call scripts as `bash <path>`). The tool picks the host's version:
   - **macOS (iTerm2):** a pane in a team tab of the coordinator's own iTerm2 window (found by its `ITERM_SESSION_ID`, so other windows are never touched), never in the coordinator's tab, at most 2 panes per tab: an idle pane first, then a split, then a new tab.
   - **Windows (Windows Terminal):** tab `T<n> <role>` in the team window (`TEAM_WINDOW`, default `agents-team`), at most 2 panes per tab; an exited session closes its own pane.

   Either way the session gets `--name <prefix>-<role>`, `--permission-mode auto`, the role prompt and the team preamble; roles in `TEAM_CHROME_ROLES` also get `--chrome`. A one-off brief: `bash agents-team/tools/start-in-tab.sh "task <folder> <brief-file>"` (see `dispatching-a-task-session`).
   - Model for one start: prefix `TEAM_ROLE_MODEL=<model id>`, e.g. a cheaper model for mechanical work (downloads, scripted checks, browser driving).
6. **Brief it** once ListAgents shows `<prefix>-<role>`: one SendMessage with its branch and SHA, issue numbers and the next items in order (or "your brief is agents-team/briefs/<file>"). Workers ask "are you the coordinator?" when the lock looks stale: answer yes.
7. **Closing:** only idle sessions that wrote their resume point: `bash agents-team/tools/close-pane.sh <T<tab>.<pane>|claude-pid>` (keys from `list-panes.sh`). It refuses the coordinator's own tab and itself.

Keep as many worker sessions as the machine and your usage plan carry; in practice up to 6 on a recent Mac and 2-3 on a mid-range PC.

## Common mistakes

- **A plain script name in Bash fails** under auto mode's checks; call `bash <path>`, one command per call.
- **The auto-mode classifier gives "no verdict" twice in a row:** stop and give the user the exact `! bash …` command to run.
- **`missing folder for <role>`:** create the worktree (step 3) first.
- **`unknown role`:** there is no `agents-team/prompts/<role>.md`. Write one, or run the work as a task session with a brief.
- **Starting roles with nothing to do.** Every live session costs tokens on every turn it takes.
- **"No reachable agents" right after a start.** New sessions can take a while to appear in ListAgents (seen on Windows) even though they run and their first message reaches you. Trust `list-panes.sh` and the role's first message; reply to the `from=` address of that message rather than to its bare name.
- **Two Chrome-driving sessions at once.** Only one session should drive the browser at a time unless each works in clearly separate tabs.
