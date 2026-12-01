---
name: resume-coordinator
description: Use when starting a fresh session to take over as the agents-team coordinator, after the team was paused, when the coordinator's session name changed, or when the user says "resume the team" or "resume the coordinator".
---

# Resuming the coordinator

A fresh session takes over from the last coordinator's written state; it never needs the old session's memory. Start it in the main checkout with `bash agents-team/tools/start-role.sh coordinator` (400k compaction window, session name `<prefix>-coordinator`, the coordinator prompt). Load `SendMessage` and `ListAgents` with ToolSearch first (they are deferred tools). To start workers afterwards, use `restarting-the-agents-team`.

**Started as `/resume-coordinator` in a plain `claude` session?** Then your first message did not carry the coordinator prompt: read `agents-team/prompts/coordinator.md` below its `---` line first, and follow it as your role. The same message often carries more of the user's day ("autopilot on"): do it after step 7.

## Steps

1. **Claim the lock.** Your session name is in ListAgents' header. If ListAgents still shows the session named in `$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock` as running, ask the user before taking over: two coordinators move main twice. Then:
   `mkdir -p "$(git rev-parse --git-common-dir)/claude-locks" && echo "<your name> $(date '+%Y-%m-%d %H:%M')" > "$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock"`
2. **Read the state, nothing more.** Follow "Token and context budget" in `agents-team/AGENTS.md`.
   - The Coordinator block under "Current resume points" in `docs/HANDOFF.md` (`grep -n '^### ' docs/HANDOFF.md`, then that range only): queues, pending GOs, pages awaiting picks, open user questions.
   - `docs/ROADMAP.md` status rows.
   - `ls "$(git rev-parse --git-common-dir)/claude-locks/"` (area locks; `win-panes/` on Windows).
   - `gh issue list --state open --json number,title,labels --jq '.[] | "#\(.number) \(.title) [\([.labels[].name]|join(","))]"'`.
3. **Trust branches over HANDOFF.** `git fetch -q --all --prune`, `git log --oneline -10 origin/main`, then for each role branch named in HANDOFF `git log --oneline origin/main..origin/<branch>`. A worker that hit a usage limit may not have updated HANDOFF; its branch, and the HANDOFF block *on its branch* (`git show origin/<branch>:docs/HANDOFF.md`), decide.
4. **Find pending GOs** and merge the ready ones with `merging-a-go`.
5. **Reach live teammates.** `bash agents-team/tools/list-panes.sh` and ListAgents. Send each live one message: you are the new coordinator (your name), anything sent to the old name in the last hour, and its current task. Dead roles with queued work are restarted with `restarting-the-agents-team`.
6. **Collect open user decisions.** Check each "Waiting on the user" item against its issue comments (`gh issue view <n> --comments`) and `git log origin/main --grep` before asking again; drop answered ones from HANDOFF.
7. **Tell the user**, in one short message: resumed as <name>, what is in flight, what needs them. If they also asked for autopilot, switch it on now with `running-on-autopilot`.

## Compact in place, never a new coordinator

At the first pause after ~15 merges or 2 active hours, or when `python3 agents-team/tools/session-size.py` flags RELOAD (300k in a 400k window), update the HANDOFF Coordinator block, then `/compact` in place (ask the user to type it if you can't). Never mid-merge. Never start a second coordinator session: in a real project two coordinators once ran at the same time, and GOs went to the old name and were lost. The name, the lock and the heartbeat stay.

Taking over after a crash or a paused team is the only new-session case (the steps above). Never hand a second ticket to a task session that finished one; start a fresh task session.

## Before you stop (outgoing coordinator)

Replace the Coordinator block in `docs/HANDOFF.md` in place (never stack a dated paragraph above the old one) with: each role's queue in order with branch names and issues; pending GOs (branch, SHA) and anything half-merged; live sessions and their pane keys; pages or questions awaiting the user; external state (links to hosted pages or designs). Commit it on main and push.

## Common mistakes

- **Re-asking answered questions.** Strike an item from "Waiting on the user" in the same turn the user answers.
- **Taking over while the old coordinator still runs.** Ask the user first.
- **Trusting HANDOFF over the branches.** `git log` decides.
- **Messaging a dead session name.** Messages to a session that is gone are lost; restart the role from HANDOFF instead.
