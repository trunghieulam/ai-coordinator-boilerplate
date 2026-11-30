# [Project] agent instructions

<!-- Template: replace every [bracketed] field, delete what doesn't apply. Keep this file short: every session reads it. -->

## Start and authority

Read [README](README.md), then [ROADMAP](docs/ROADMAP.md) and your role's block in [HANDOFF](docs/HANDOFF.md). Current user instructions prevail. Specs (`docs/specs/`) refine the direction, ADRs (`docs/adr/`) record decisions, plans implement specs. Research notes in `docs/research/` are input, not decisions.

[One paragraph: what the project is, who it is for, and anything agents must never do (e.g. copy a competitor's names or assets).]

## Skill routing

| Work | Read |
|---|---|
| Working as a member of the agents team (roles, ownership, messages, merging, token budget) | [agents-team/AGENTS.md](agents-team/AGENTS.md) |
| Coordinator: taking over, restarting roles, dispatching a ticket, merging a GO, pausing, autopilot | [resume-coordinator](.claude/skills/resume-coordinator/SKILL.md), [restarting-the-agents-team](.claude/skills/restarting-the-agents-team/SKILL.md), [dispatching-a-task-session](.claude/skills/dispatching-a-task-session/SKILL.md), [merging-a-go](.claude/skills/merging-a-go/SKILL.md), [pausing-the-team](.claude/skills/pausing-the-team/SKILL.md), [running-on-autopilot](.claude/skills/running-on-autopilot/SKILL.md) |
| More than one machine (main coordinator + per-host sub-coordinators) | [coordinating-across-machines](.claude/skills/coordinating-across-machines/SKILL.md) |
| Token burn: a session's self-check; a team audit that updates the rules | [check-token-burn](.claude/skills/check-token-burn/SKILL.md), [diag-token-burn](.claude/skills/diag-token-burn/SKILL.md) |
| Asking ChatGPT or another web chat AI in Chrome | [asking-a-web-chat-ai](.claude/skills/asking-a-web-chat-ai/SKILL.md) (start the session with `--chrome`) |
| Domain terms, ADRs | `mattpocock-skills:domain-modeling` |
| Stress-testing a plan or a ticket | `mattpocock-skills:grilling` |
| Research with sources | `mattpocock-skills:research` |
| Test-first code | `mattpocock-skills:tdd` |
| Hard bugs | `mattpocock-skills:diagnosing-bugs` (add logs first) |
| Reviewing a branch | `mattpocock-skills:code-review` |
| PR bodies | `mattpocock-skills:pr` |

## Hosts

[List each machine and what it is for, e.g.:]
- **[Mac]**: the main coordinator; [logic, server, docs].
- **[Windows PC]**: the windows sub-coordinator; [builds, GPU work, Windows checks].
- **[Laptop]**: the laptop sub-coordinator; [small tasks, smoke tests on cheap hardware].

Report a check that needs another machine as "not run (no <host>)", never as passed.

## Commands

- Tests: `[TEAM_TEST_CMD, e.g. npm test]`; iterate with `[the filter form]`.
- Setup in a fresh worktree: `[TEAM_SETUP_CMD, e.g. npm ci]`.
- [Build, lint, run commands.]

## Session discipline

- Implement only your task. Before every `git add`, run `git diff --stat HEAD` and stage only your task's files. Never commit or delete files unrelated to your task.
- One branch per task, off `origin/main`. Only the coordinator moves main.
- Debugging: add logs first, read them, then fix.
- Update the owning spec or ADR for a changed decision, `docs/ROADMAP.md` only with evidence, and your HANDOFF block at each milestone (GO sent, merged, blocked, paused).
- Report what passed, what was not run, any unrelated state left alone, and the exact next task.
- Token budget, also for solo sessions: follow "Token and context budget" in [agents-team/AGENTS.md](agents-team/AGENTS.md).

## Issue tracker

GitHub Issues on `[owner/repo]` via `gh`. Every task has a Target, acceptance criteria checkable by a named test, capture or command, and Out of scope. ROADMAP owns status and HANDOFF owns role queues; a closed issue is not milestone evidence.
