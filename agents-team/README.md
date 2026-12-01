# Agents team

Who does what, how each session starts, and how the team pauses and resumes. Shared rules: [AGENTS.md](AGENTS.md). Project settings: [team.env](team.env).

## Roles

| Role | Runs as | Owns | Folder |
|---|---|---|---|
| Coordinator | Claude Code session in the main checkout (`<prefix>-coordinator`) | Plan, task order, GitHub issues, merges to main, user decisions, `agents-team/**`, the Coordinator block of `docs/HANDOFF.md`, `docs/ROADMAP.md` | `.` |
| Sub-coordinator | One session per extra machine (`<prefix>-<host>-coordinator`); see [coordinating-across-machines](../.claude/skills/coordinating-across-machines/SKILL.md) | That machine's lane and its worker panes | that machine's checkout |
| Architect | Pane session | Direction, specs, ADRs, glossary, architecture, milestone breakdown into issues | `.claude/worktrees/architect` |
| Designer | Pane session with `--chrome` | UX, visual language, copy, `docs/design/**` | `.claude/worktrees/designer` |
| Engineer | Pane session, or one task session per ticket | Product code, tests, CI | `.claude/worktrees/engineer` or `.claude/worktrees/<task>` |
| Researcher | Background sub-agent the coordinator launches per deep decision ([prompt](prompts/researcher.md)) | One report in `docs/research/` | none |
| Reviewer | Fresh-context sub-agent at gates ([prompt](prompts/reviewer.md)) | One review in `docs/validation/` | none |

Start a role only when it has a queued task. Add a role by adding `prompts/<role>.md` (the text below its first `---` line is the prompt).

## Starting a session

1. The coordinator creates the role's worktree if missing: `git worktree add .claude/worktrees/<role> -b <role>/<issue>-<slug> origin/main`.
2. It starts the role with `bash agents-team/tools/start-in-tab.sh <role> [<tab>]`, which runs the host's version:
   - **macOS (iTerm2):** panes go into tabs of the coordinator's own iTerm2 window (found by its `ITERM_SESSION_ID`, so other windows are never touched), never into the coordinator's tab, at most two panes per tab: an idle pane first, then a split, then a new tab.
   - **Windows (Windows Terminal):** team tabs open in their own window, `agents-team` (`TEAM_WINDOW`), titled `T<n> <role>`, at most two panes per tab.
3. `start-role.sh` runs `claude` in the role's folder with: the shared team preamble, the role prompt from `prompts/`, `--name <prefix>-<role>` (so ListAgents shows it), the role's compaction window and `--permission-mode auto`. Roles in `TEAM_CHROME_ROLES` also get `--chrome`. Per-start overrides: `TEAM_ROLE_MODEL`, `TEAM_ROLE_FLAGS`, `TEAM_ROLE_COMPACT`, `TEAM_ROLE_EFFORT`, `TEAM_PERMISSION_MODE`.
4. The session's first message to the coordinator reports pwd, branch and HEAD. Its task is its HANDOFF block or the coordinator's brief in `briefs/`.

A one-off session with its own brief: `bash agents-team/tools/start-in-tab.sh "task <folder> <brief-file>"` (paths without spaces). Its name is `<prefix>-task-<brief basename>`.

## Pausing and resuming

The team can stop at any time and come back in brand-new sessions; nothing lives only in a session's memory.

- **Pause** (user asks, usage limit, end of day): [pausing-the-team](../.claude/skills/pausing-the-team/SKILL.md). Every role commits its work in progress to its own branch, pushes it, replaces its block in `docs/HANDOFF.md` and replies "paused"; the coordinator closes the panes and writes its own block last.
- **Resume**: `bash agents-team/tools/start-role.sh coordinator` runs [resume-coordinator](../.claude/skills/resume-coordinator/SKILL.md) (claims the lock, reads HANDOFF and the branches), then [restarting-the-agents-team](../.claude/skills/restarting-the-agents-team/SKILL.md) starts only the roles with queued work.
- **Merge**: [merging-a-go](../.claude/skills/merging-a-go/SKILL.md).

## Tools

| Tool | Use |
|---|---|
| [tools/start-role.sh](tools/start-role.sh) | Starts one role's `claude` session in its folder with its prompt (called by the pane tools) |
| [tools/start-in-tab.sh](tools/start-in-tab.sh), [tools/list-panes.sh](tools/list-panes.sh), [tools/close-pane.sh](tools/close-pane.sh) | Host-neutral entry points: run `mac/` on macOS, `win/` otherwise |
| [tools/mac/](tools/mac/lib-mac.sh) | iTerm2: start a role in a team pane; list panes (key `T<tab>.<pane>`, tty, claude pid, `--name`); close a session (`/exit`, then the pane; never the coordinator's tab); [stuck-workers.py](tools/mac/stuck-workers.py) flags silent workers |
| [tools/win/](tools/win/lib-win.sh) | Windows Terminal: start a role in a pane of the team window; list live team panes (key `T<n>.<winpid>`); stop an idle session (its pane closes itself); [close-dead-panes.sh](tools/win/close-dead-panes.sh) finds panes left open after their session ended |
| [tools/merge-go.sh](tools/merge-go.sh) | Merge, verify (`TEAM_TEST_CMD` on the merge result), push, clean up; `--train` for several GOs |
| [tools/affected-tests.sh](tools/affected-tests.sh) | Example tier script for `TEAM_AFFECTED_CMD`: tier 0-3 and the test files a merge needs |
| [tools/team-status.sh](tools/team-status.sh) | One-call status for the heartbeat: main, panes, locks with age, each worktree ahead/pushed/dirty |
| [tools/run-locked.sh](tools/run-locked.sh) | Run a command holding a shared-resource lock (`gpu`, a device): waits, removes only its own lock, logs who held it |
| [tools/clean-worktrees.sh](tools/clean-worktrees.sh), [tools/park-identical-untracked.sh](tools/park-identical-untracked.sh) | Remove finished worktrees; unblock a fast-forward held up by identical untracked copies |
| [tools/check-token-burn.py](tools/check-token-burn.py), [tools/session-size.py](tools/session-size.py) | A session's own rule check; live context sizes (RELOAD / NEW flags) |
| [tools/token-audit.py](tools/token-audit.py), [tools/token-audit-detail.py](tools/token-audit-detail.py), [tools/time-audit.py](tools/time-audit.py) | Audits over a window of transcripts (see `diag-token-burn`) |
| [hooks/](hooks/README.md) | Optional hooks: oversized images, chasing main, second compaction |

On Windows, pane state lives in `$(git rev-parse --git-common-dir)/claude-locks/win-panes/`, with a start/exit log in `claude-locks/win-panes.log`.

## Tests for the tools

```bash
bash agents-team/tools/test-merge-go.sh          # throwaway repos: ff, merge, conflict, red, refused push, trains, tiers
bash agents-team/tools/test-check-token-burn.sh  # fixture transcripts
bash agents-team/tools/test-start-role-effort.sh # fake claude on PATH
bash agents-team/tools/test-affected-tests.sh    # throwaway repo: tiers 0-3, FILES
bash agents-team/tools/test-run-locked.sh        # throwaway repo: serialized runs, foreign lock kept, release on TERM
bash agents-team/tools/mac/test-stuck-workers.sh # fixture panes and transcripts
bash agents-team/hooks/test-hooks.sh             # hook guards and the compaction counter
```
