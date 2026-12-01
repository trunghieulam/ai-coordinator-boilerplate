# Demo: a four-role team builds `pomo`

A walkthrough of one working day on a toy project, start to finish, with the real commands. About 10 minutes to read.

**The project.** `pomo` is a tiny Python CLI: `pomo start 25` runs a focus timer in the terminal, `pomo log` shows today's finished sessions. Its test command is `python -m pytest -q`.

**The team.** The Coordinator (you talk to it), a Researcher sub-agent (one decision), an Engineer and a Designer, each in its own iTerm2 pane on a Mac. The Windows Terminal version is the same commands in Git Bash; the differences are noted at the end.

Files in this folder:
- [briefs/2026-12-01-research-log-storage.md](briefs/2026-12-01-research-log-storage.md): the Researcher's filled-in prompt
- [briefs/2026-12-01-engineer-3-start-command.md](briefs/2026-12-01-engineer-3-start-command.md): a task brief for the Engineer
- [briefs/2026-12-01-designer-4-terminal-output.md](briefs/2026-12-01-designer-4-terminal-output.md): a task brief for the Designer
- [HANDOFF.sample.md](HANDOFF.sample.md): `docs/HANDOFF.md` at the end of the day, after "pause the team"

---

## 0. Set up the repo (once, 5 minutes)

```bash
mkdir pomo && cd pomo && git init -b main
cp -r /path/to/ai-coordinator-boilerplate/{AGENTS.md,CLAUDE.md,agents-team,.claude,docs} .
# agents-team/team.env: set the test command the merge verify runs
sed -i.bak 's|^: "${TEAM_TEST_CMD:=}"|: "${TEAM_TEST_CMD:=python -m pytest -q}"|' agents-team/team.env && rm agents-team/team.env.bak
git add -A && git commit -m "Add the agents team" && gh repo create pomo --private --source . --push
gh issue create -t "Where does pomo keep its session log?" -b "Decision needed before #3."
gh issue create -t "Skeleton: pyproject.toml, pomo/cli.py with an empty main(), tests/" -b "Done by hand."  # #2, close it once pushed
gh issue create -t "pomo start <minutes>: timer + log entry" -b "Target: ... Acceptance criteria: ..."
gh issue create -t "Terminal output: progress line, colours, NO_COLOR" -b "Target: ... Acceptance criteria: ..."
```

Fill the `[bracketed]` fields in `AGENTS.md` and `agents-team/prompts/{coordinator,engineer,designer}.md` (two lines each for a toy project: "a tiny Python 3.12 CLI, stdlib only, pytest").

## 1. Start the Coordinator

Open iTerm2 in the repo and run:

```bash
bash agents-team/tools/start-role.sh coordinator
```

The session is named `team-coordinator`. It runs `resume-coordinator`: claims `.git/claude-locks/coordinator.lock`, reads the (empty) HANDOFF and ROADMAP, lists the three issues, and says:

> Resumed as team-coordinator. Nothing in flight. Queue: #1 (decision), #3 engineer, #4 designer. #3 waits on #1.

Optional: type `/remote-control` so you can follow and answer it from your phone.

## 2. A Researcher sub-agent settles a decision

You: *"Research #1 before anyone builds. I want something I can open in a text editor."*

The Coordinator fills [`agents-team/prompts/researcher.md`](../../agents-team/prompts/researcher.md) (the result is [this brief](briefs/2026-12-01-research-log-storage.md)) and launches it as a **background sub-agent**, not a pane: it is one-shot, open-ended reading, and only its 10-line summary comes back into the Coordinator's context. A few minutes later:

> Research #1 done: JSON Lines in the user data dir (one object per session, append-only), over CSV (quoting, no schema) and SQLite (not human-readable). Note: docs/research/2026-12-01-session-log-storage.md. Recommend: accept as ADR 0001. Your call?

You: *"Accept."* The Coordinator commits the note and `docs/adr/0001-session-log-jsonl.md` ("accepted, the user 2026-12-01"), closes #1 with a link, and unblocks #3.

## 3. Start the Engineer and the Designer in panes

The Coordinator writes the two task briefs ([engineer](briefs/2026-12-01-engineer-3-start-command.md), [designer](briefs/2026-12-01-designer-4-terminal-output.md)), commits them to main, creates the worktrees and starts both:

```bash
git worktree add -q .claude/worktrees/3-start-command -b engineer/3-start-command origin/main
git worktree add -q .claude/worktrees/4-terminal-output -b designer/4-terminal-output origin/main
bash agents-team/tools/start-in-tab.sh "task .claude/worktrees/3-start-command .claude/worktrees/3-start-command/agents-team/briefs/2026-12-01-engineer-3-start-command.md"
bash agents-team/tools/start-in-tab.sh "task .claude/worktrees/4-terminal-output .claude/worktrees/4-terminal-output/agents-team/briefs/2026-12-01-designer-4-terminal-output.md"
bash agents-team/tools/list-panes.sh
```

```
T1.1  /dev/ttys004  claude=81214  team-coordinator (coordinator tab)
T2.1  /dev/ttys007  claude=81390  team-task-2026-12-01-engineer-3-start-command
T2.2  /dev/ttys008  claude=81455  team-task-2026-12-01-designer-4-terminal-output
```

Both panes are in tab 2 of the Coordinator's iTerm2 window, side by side. You can click into either one at any time to watch it work or answer it directly. The Designer's brief mentions Chrome, so its session got `--chrome`; the Engineer's didn't, so it starts with `--strict-mcp-config` and no browser tools in its context.

Each worker's first message is one line:

> team-task-…-engineer-3-start-command: pwd .claude/worktrees/3-start-command, branch engineer/3-start-command, HEAD 7c1e0d2.

## 4. A question mid-ticket

The Designer needs a call the brief doesn't cover:

> Question (#4): colour the progress bar by phase (green focus, blue break) or keep one accent colour? Recommend one accent + a text label, because colour alone fails for colour-blind users and NO_COLOR terminals.

The Coordinator knows you decided "accessible first" in the prompt's "Decided by the user" line, so it answers from that, without asking you. Anything it can't settle goes to you as one question with a recommendation.

## 5. The GO

When the Engineer is done it pushes its branch and sends exactly one message:

```
GO #3 pomo start: branch engineer/3-start-command, SHA 4f2a9c1
files: pomo/cli.py, pomo/timer.py, pomo/log.py, tests/test_start.py, tests/test_log.py
tests: 14 passed in 0.41s (python -m pytest -q, after merging origin/main once)
token check: 0 FAIL, 1 WARN (three reads)
not run: Windows (no Windows host)
```

Then it exits. One ticket per session.

## 6. The merge

The Coordinator runs the Spec axis of `mattpocock-skills:code-review` against #3's acceptance criteria, then:

```bash
bash agents-team/tools/merge-go.sh engineer/3-start-command 4f2a9c1
```

```
--- scope: origin/main...engineer/3-start-command
 pomo/cli.py         | 41 ++++++++++
 ...
merge-go: engineer/3-start-command 4f2a9c1 -> main 9b03e11 (merge), tier 3, 14 passed in 0.38s, pushed; removed 2 worktree(s)
```

`merge-go.sh` built the merge commit without touching the checkout, ran `python -m pytest -q` on it in a throwaway worktree, pushed only because it was green and main hadn't moved, then removed the task and verify worktrees. The Coordinator closes the pane (`bash agents-team/tools/close-pane.sh T2.1`), closes #3 with the evidence, and tells you:

> Merged #3 (9b03e11, 14 tests green on merged main). #4 still running. Nothing needs you.

When the Designer's docs-only GO lands, `merge-go.sh` sees no code change (tier 0) and merges it without running the suite.

## 7. Your daily: two prompts

Sections 1–6 showed the machinery once. You don't drive it step by step: from now on, a working day is one prompt to start and one to stop.

**Start your shift.** Open the repo folder, update Claude Code and start a session:

```bash
cd pomo
claude update
claude
```

Then one prompt:

```
/resume-coordinator Resume the team, autopilot on
```

Turn Remote Control on (`/remote-control`) and go get your coffee; you can follow and answer from your phone. From that one prompt, without asking you, the Coordinator:
1. claims `coordinator.lock` and reads where the team stopped: its HANDOFF block ([yesterday's](HANDOFF.sample.md)), the ROADMAP, the open issues and every role branch (a branch wins over HANDOFF);
2. merges any GO that was waiting, verified on the merge result;
3. picks up the stopped tickets and the new ones: it grills each new one until it has a target and acceptance criteria, writes the briefs and spawns the Engineer, the Designer and task sessions in panes;
4. switches autopilot on: a heartbeat every half hour merges GOs, restarts dead panes, gives idle slots the next ticket and gives a session past its second compaction a fresh one. Questions it would have asked you become "Autopilot decision (veto-able)" comments on the issues. Money, publishing and anything that needs your eyes wait in your column.

> Resumed as team-coordinator. Restarted the Designer on #8 (paused at 5e0b2d4). Started #6 in a task session; #7 gated, waits for a free slot. Autopilot on since 09:02. Your column: try `pomo start 1` (bell volume, #9).

**End your shift.**

You: *"After the recent tasks are done, pause the whole team."*

The Coordinator stops the heartbeat and starts nothing new. It waits for the running tickets' GOs and merges each one; a ticket that has only just started gets a pause instead of a wait. Every worker commits and pushes its branch, writes its resume point and replies `paused <branch> <sha>`. The Coordinator closes the other sessions' panes, copies their blocks into main's HANDOFF, writes its own block last (shaped like [yesterday's](HANDOFF.sample.md)), pushes, and reports:

> Paused. Merged today: #8 (7d2e9b0, docs only), #6 (e81c4d2, 21 passed), #7 (0b9a3f5, 24 passed). Decided on autopilot: `pomo stats` weeks start on Monday (veto-able, see #7). Paused: nothing. Your column: #9 bell. Resume with `/resume-coordinator`. Ready to exit.

You exit. Nothing depended on today's sessions' memory: tomorrow's first prompt starts from git and HANDOFF.

`bash agents-team/tools/start-role.sh coordinator` is the same start with the session name `team-coordinator` and the 400k compaction window set for you; type "autopilot on" once it has resumed.

## On Windows

Same commands in Git Bash. `start-in-tab.sh` opens the panes in a separate Windows Terminal window called `agents-team`, with tabs titled `T1 task`, `T2 task`; `list-panes.sh` prints keys like `T1.18244`, and `close-pane.sh` stops the session so its pane closes itself. If a pane stays open after its session ended, `bash agents-team/tools/win/close-dead-panes.sh` lists it (`--close` closes it).
