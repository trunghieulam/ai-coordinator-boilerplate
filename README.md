# AI Coordinator Boilerplate

A boilerplate for running a team of Claude Code sessions as an AI agents team. A **Coordinator** session plans the work, dispatches it to role sessions (engineer, designer, architect, researcher, reviewer, …) and talks to them through `SendMessage` and `ListAgents`. Its skills and tools raise quality and cut token use across the whole implementation cycle: each ticket is grilled before it runs, each merge is verified before it lands, and each session checks its own token burn against rules measured on real projects.

It is built around three ideas:
- **Convenient.** Remote control of one main coordinator and a few sub-coordinators on different machines, from wherever you are.
- **Central.** Teammates report to their coordinator, not to you. You talk to one session, which batches what needs you into one question with a recommendation.
- **Automatic.** Autopilot on: the coordinator decides, merges and dispatches on its own, logs every decision as veto-able, and saves only money, publishing and taste calls for you. Autopilot off: it reports and goes back to asking.

It scales from a very small project (one coordinator, one engineer pane) to medium and larger ones (several standing roles, task sessions per ticket, a sub-coordinator per machine), and it is built for the solo developer who wants a team without managing one.

## Why

Running several Claude Code sessions by hand works until it doesn't: you become the message bus, sessions forget what they were doing after a limit or a reboot, two branches that each pass their tests break main together, and token use quietly doubles. This repo is the set of rules, skills and scripts that fixed those problems in practice.

| Problem | What the boilerplate does |
|---|---|
| You relay every message between sessions | Roles message the coordinator with `SendMessage`; you talk to one session |
| Sessions lose their state on a pause, a limit or a reboot | Every role writes a resume point to `docs/HANDOFF.md` and pushes its branch; any fresh session can pick it up |
| Sub-agents fill the coordinator's context and you can't see them work | Each role is its own visible session in an iTerm2 or Windows Terminal pane, with its own context window |
| "No conflicts" merges that don't build | `merge-go.sh` runs your test command on the merge result in a throwaway worktree and pushes only on green |
| Token burn you can't explain | `check-token-burn.py` checks each session against the rules; the audit tools find the next causes |
| Work on two or three machines | One main coordinator owns main; each extra machine has a sub-coordinator with its own lane |

## The owner's practice

I built this during 3D game development, with three coordinators on three machines:
- a **mac-coordinator** for the logic, the server, the game lore and the docs; it owns main;
- a **windows-coordinator** for the renders, character model building and Windows builds;
- a **laptop-coordinator** for small tasks and test runs on a cheap device.

Every rule in [agents-team/AGENTS.md](agents-team/AGENTS.md) came out of token audits of those sessions and of earlier projects. Some of the numbers (weighted tokens: input 1, cache read 0.1, cache write 1.25-2, output 5):

| Lesson | Evidence |
|---|---|
| **One ticket per session.** A session exits after its GO; a fresh one takes the next ticket | Cut the median engineer session from **7.4M to 0.9M** weighted tokens |
| **Context size is the cost.** Every call re-reads the whole session | **98 %** of tokens were cache reads |
| **Second compaction = new session** | One designer session compacted 11 times and burned **19.5M** |
| **Lean orientation:** read specs and code by section | Task sessions reached **85-164k** before their first edit, then compacted 2-5 times |
| **No chasing main:** merge `origin/main` once, right before the suite | **68 of 177** task sessions in two days merged main 2+ times, each with a suite re-run |
| **No coordinator forks** | **39** forks of the coordinator cost **16.8M** in one day |
| **Verify the merge, not the branch** | Two branches that each passed alone broke main for 20 minutes |
| **Hooks that rewrite commands break auto mode** | **1,011** refused calls (~**10M**) in four days, 82 % in a later `&&` segment |
| **Bound every output** | One unbounded test run printed **177k** characters into the coordinator |
| **Clean up worktrees** | **339** finished worktrees once filled the disk |

## Quickstart

1. **Copy the team into your repo** (or create a repo from this template):
   ```bash
   cp -r ai-coordinator-boilerplate/{AGENTS.md,CLAUDE.md,agents-team,.claude,docs} your-repo/
   ```
2. **Set your project in [agents-team/team.env](agents-team/team.env)**, at least `TEAM_TEST_CMD` (e.g. `npm test`, `python -m pytest -q`, `go test ./...`).
3. **Fill the `[bracketed]` fields** in `AGENTS.md` and `agents-team/prompts/*.md`: what the project is, its stack, what you already decided.
4. **Install Matt Pocock's skills** (below); the prompts call them by name.
5. **Optional:** wire the hooks in [agents-team/hooks/](agents-team/hooks/README.md).
6. **Start the coordinator** in the main checkout, in iTerm2 (macOS) or Git Bash in Windows Terminal (Windows):
   ```bash
   bash agents-team/tools/start-role.sh coordinator
   ```
7. Tell it what you want built. It files issues, asks you only what it must, and starts roles in panes with `bash agents-team/tools/start-in-tab.sh <role>`.

The [demo](examples/demo/README.md) walks through the first day on a toy CLI in about ten minutes: a research spike, an Engineer and a Designer in panes, a GO, a merge, then the two-prompt daily.

### Settings

`agents-team/team.env` is sourced by the shell tools; a variable already set in the environment wins.

| Variable | Default | Used for |
|---|---|---|
| `TEAM_TEST_CMD` | none (code GOs refuse to merge) | The full suite; `merge-go.sh` runs it on the merge result |
| `TEAM_SETUP_CMD` | none | Run first in a fresh verify worktree (`npm ci`, `pip install -e .`) |
| `TEAM_AFFECTED_CMD` | none | Optional tier script that narrows the suite (see `merge-go.sh`) |
| `TEAM_CODE_PATHSPEC` | everything but `*.md`, `docs/`, `agents-team/`, `.claude/` | What counts as code: a GO that touches none of it skips the suite |
| `TEAM_PREFIX` | `team` | Session names: `team-coordinator`, `team-engineer`, `team-task-<brief>` |
| `TEAM_PROJECT` | the repo folder name | The project name in each session's preamble |
| `TEAM_HOST` | `mac`, `windows` or `linux` | Sub-coordinator name `<prefix>-<host>-coordinator` |
| `TEAM_CHROME_ROLES` | `designer` | Standing roles started with `--chrome` |
| `TEAM_WINDOW` | `agents-team` | The Windows Terminal window that holds team tabs |
| `TEAM_ROLE_MODEL`, `TEAM_ROLE_EFFORT`, `TEAM_ROLE_COMPACT`, `TEAM_ROLE_FLAGS`, `TEAM_PERMISSION_MODE` | (per start) | Overrides for one `start-in-tab.sh` call |
| `TEAM_TRANSCRIPT_GLOB` | `*<repo folder>*` | Which `~/.claude/projects/` folders the Python audit tools read (environment only) |

## Your daily

Once the team is set up, a working day is two prompts.

**Start your shift.** Open the repo folder, update Claude Code (`claude update`), start `claude`, and type:

```
/resume-coordinator Resume the team, autopilot on
```

Turn on Remote Control (`/remote-control`) so you can go get your coffee and follow along from your phone. After that one prompt, the coordinator does the rest:
- reads where the team last stopped: its HANDOFF block, the ROADMAP, the open issues and every role branch;
- merges the GOs that were waiting, verified on the merge result;
- picks up the stopped tickets and the new ones, grills each new one, writes the briefs and starts the other agents in panes;
- keeps going on autopilot: a heartbeat every half hour merges GOs, restarts dead sessions and keeps the worker slots full. Each call it makes alone is logged as veto-able. Money, publishing and taste calls wait in your column.

**End your shift.** *"After the recent tasks are done, pause the whole team."* The coordinator stops autopilot and starts nothing new, waits for the running tickets and merges them, closes the other agent sessions, writes every role's resume point and its own into `docs/HANDOFF.md`, pushes, and tells you it is ready to exit. Tomorrow's first prompt starts from there.

`bash agents-team/tools/start-role.sh coordinator` is the same start with the session name and the 400k compaction window set for you; say "autopilot on" once it has resumed. The [demo](examples/demo/README.md#7-your-daily-two-prompts) shows a day of it.

## How the team runs

```mermaid
flowchart LR
  U([You]) <-->|one question at a time,<br/>Remote Control| C[Main coordinator<br/>owns main]
  C <-->|SendMessage| W[Windows sub-coordinator]
  C <-->|SendMessage| L[Laptop sub-coordinator]
  C -->|start-in-tab.sh| E[Engineer pane]
  C -->|start-in-tab.sh| D[Designer pane]
  C -->|start-in-tab.sh| A[Architect pane]
  C -.->|background sub-agent| R[Researcher]
  C -.->|fresh-context sub-agent| V[Reviewer]
  W -->|start-in-tab.sh| WE[Windows worker panes]
  E -->|GO: branch, SHA, tests| C
  D -->|GO| C
  W -->|GO / not run on this host| C
  C -->|merge-go.sh: verify, push| M[(origin/main)]
```

1. **Plan.** The coordinator reads `docs/HANDOFF.md`, `docs/ROADMAP.md` and the issues. Deep decisions get a Researcher sub-agent first; every ticket is grilled until it has a target, acceptance criteria and an out-of-scope line.
2. **Dispatch.** Standing roles get a pane from `start-in-tab.sh`; one-off tickets get a task session with a written brief in `agents-team/briefs/`. Each runs in its own git worktree on its own branch.
3. **Work.** Roles message the coordinator only for a GO or a blocker. They run their own tests and `check-token-burn.py`.
4. **Merge.** On a GO the coordinator checks scope and the spec, then `merge-go.sh` builds the merge commit, runs your suite on it, pushes only on green, and cleans up the worktrees.
5. **Pause and resume.** "Pause the team" leaves a resume point per role in HANDOFF and on each branch; `start-role.sh coordinator` picks everything up in fresh sessions.

## Panes: iTerm2 on macOS, Windows Terminal on Windows

Roles are **separate, visible Claude Code sessions in terminal panes**, not child sub-agents of the coordinator. That is the main design choice:
- you can watch any role work and type into it directly;
- each role has its own context window, so a long ticket never fills the coordinator's;
- a role survives the coordinator compacting or restarting, and reports to the new one;
- sessions find each other by name (`--name team-engineer`) through `ListAgents` and talk through `SendMessage`.

On **macOS**, `start-in-tab.sh` drives iTerm2 through AppleScript: it puts roles into tabs of the coordinator's own window (never another project's window, never the coordinator's tab), two panes per tab, reusing idle panes first. `list-panes.sh` prints `T<tab>.<pane>` keys with the tty, the claude pid and the session name; `close-pane.sh` types `/exit` and closes the pane.

On **Windows**, `start-in-tab.sh` opens tabs titled `T<n> <role>` in a separate Windows Terminal window (`agents-team`), two panes per tab, through `wt.exe` from Git Bash; `list-panes.sh` and `close-pane.sh` track them through state files in `.git/claude-locks/win-panes/`, and `close-dead-panes.sh` finds panes left open after their session ended.

Sub-agents are still used where they fit: a Researcher for one open-ended spike, a Reviewer for a fresh-context review, both returning a short summary.

## Skills

In `.claude/skills/`; Claude Code loads them by name.

| Skill | Use |
|---|---|
| [resume-coordinator](.claude/skills/resume-coordinator/SKILL.md) | A fresh session takes over as coordinator: lock, state, branches, pending GOs |
| [restarting-the-agents-team](.claude/skills/restarting-the-agents-team/SKILL.md) | Start or restart standing roles in iTerm2 or Windows Terminal panes |
| [dispatching-a-task-session](.claude/skills/dispatching-a-task-session/SKILL.md) | The ticket gate, the brief, one-off task sessions, file lanes |
| [merging-a-go](.claude/skills/merging-a-go/SKILL.md) | Scope, spec check, `merge-go.sh`, trains, clean-up |
| [pausing-the-team](.claude/skills/pausing-the-team/SKILL.md) | Pause every role with a resume point; resume later in fresh sessions |
| [running-on-autopilot](.claude/skills/running-on-autopilot/SKILL.md) | Autopilot on/off: what the coordinator decides alone, the heartbeat, the report |
| [coordinating-across-machines](.claude/skills/coordinating-across-machines/SKILL.md) | Main coordinator + per-host sub-coordinators, locks, cross-machine messages |
| [check-token-burn](.claude/skills/check-token-burn/SKILL.md) | What each `check-token-burn.py` verdict means and what to do now |
| [diag-token-burn](.claude/skills/diag-token-burn/SKILL.md) | A token audit: measure, score old fixes, add rules with checks |
| [asking-a-web-chat-ai](.claude/skills/asking-a-web-chat-ai/SKILL.md) | Ask ChatGPT or another web chat AI in Chrome and read the whole answer |

Role prompts are in [agents-team/prompts/](agents-team/prompts/): coordinator, sub-coordinator, engineer, designer, architect, researcher, reviewer.

## Tools

In `agents-team/tools/`. Shell tools run in bash (macOS, Linux, Git Bash on Windows); Python tools need Python 3.8+ and no packages.

| Tool | Use |
|---|---|
| `start-role.sh` | Start one role's `claude` session in its folder, with its prompt, name, compaction window and permission mode |
| `start-in-tab.sh`, `list-panes.sh`, `close-pane.sh` | Pane tools; run the `mac/` (iTerm2) or `win/` (Windows Terminal) version for the host |
| `mac/stuck-workers.py` | Flag worker panes whose transcript stopped growing without a GO |
| `win/close-dead-panes.sh` | Find (and `--close`) Windows Terminal panes left open after their session ended |
| `merge-go.sh` | Merge a GO (or a `--train` of GOs), verify with `TEAM_TEST_CMD`, push only on green, clean up |
| `affected-tests.sh` | Example tier script for `TEAM_AFFECTED_CMD`: tier 0-3 and the test files a merge needs, from `TEAM_TEST_DIRS`, `TEAM_FULL_SUITE_PATHS` and `TEAM_GUARD_TESTS` |
| `team-status.sh` | One call for the heartbeat: main's head, panes, locks with their age, each worktree's ahead/pushed/dirty state |
| `run-locked.sh` | Run a command holding a shared-resource lock (`run-locked.sh gpu <cmd>`): waits, removes only its own lock, logs who held it |
| `clean-worktrees.sh` | Remove finished worktrees (skips live panes, unpushed branches, real untracked files) |
| `park-identical-untracked.sh` | Unblock a fast-forward held up by byte-identical untracked copies |
| `check-token-burn.py` | A session's own check against the token rules; `--since` for the whole team |
| `session-size.py` | Live context size per session; flags RELOAD (coordinator) and NEW (worker past its 2nd compaction) |
| `token-audit.py`, `token-audit-detail.py`, `time-audit.py` | Audits over a window of transcripts: weight by session, role, trigger, tool, file; wall and tool-wait time |
| `../hooks/team_hooks.py` | Optional hooks: oversized images, chasing main, second compaction |

Each tool with logic has a test that runs offline: `test-merge-go.sh`, `test-check-token-burn.sh`, `test-start-role-effort.sh`, `test-affected-tests.sh`, `test-run-locked.sh`, `mac/test-stuck-workers.sh`, `../hooks/test-hooks.sh`.

## Token-burn diagnosis

Three layers, from cheap to thorough:
1. **Self-check, every session.** `python3 agents-team/tools/check-token-burn.py`, chained onto a call the session makes anyway, before the first edit and before the GO. It reads the session's own transcript and prints at most 6 lines: FAILs, the top WARNs, each with its fix. The GO carries its summary line (`token check: 0 FAIL, 1 WARN`).
2. **Heartbeat, the coordinator.** `session-size.py` and `check-token-burn.py` in one command: compact the coordinator in place at RELOAD, give a worker flagged NEW a fresh session.
3. **Audit, every few team days.** The `diag-token-burn` skill, run as a task session: `check-token-burn.py --since`, `token-audit-detail.py --detail` and `time-audit.py` write to logs; the audit scores the last audit's fixes, finds the top causes with evidence, and adds or changes rules. A rule only counts if it has a check (a verdict, a hook or a tool default) that was seen failing on a real past session.

## Matt Pocock's skills

The prompts and skills call several of [Matt Pocock's skills](https://github.com/mattpocock/skills) (MIT) by name: `tdd` and `diagnosing-bugs` (Engineer), `domain-modeling` and `grilling` (Architect, ticket gate), `research` (Researcher), `code-review` (Reviewer, coordinator's spec check), `pr` (PR bodies). They are not copied here; install them from Claude Code's official plugin marketplace:

```
/plugin marketplace add anthropics/claude-plugins-official
/plugin install mattpocock-skills@claude-plugins-official
```

The first line is only needed if the official marketplace isn't already listed in `/plugin`. The skills then appear as `mattpocock-skills:<name>`.

## Requirements

- [Claude Code](https://docs.claude.com/en/docs/claude-code), signed in, with session names (`--name`), `SendMessage`/`ListAgents` and auto permission mode available on your plan. Remote Control for driving sessions on other machines.
- `git` 2.38 or newer (`merge-go.sh` uses `git merge-tree --write-tree`) and [`gh`](https://cli.github.com/), signed in.
- macOS: [iTerm2](https://iterm2.com/) (the pane tools use its AppleScript API).
- Windows: [Windows Terminal](https://aka.ms/terminal) and Git Bash (Git for Windows); PowerShell 5.1 (built in).
- Python 3.8+ for the audit tools and hooks; bash 3.2+ for the shell tools.
- Optional: `ffmpeg` on Windows or Linux for the image-resize command the `read` hook suggests.

## License

[MIT](LICENSE), 2026, trunghieulam.
