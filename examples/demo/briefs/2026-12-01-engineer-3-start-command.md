# Engineer: #3 `pomo start <minutes>`

Read `agents-team/prompts/engineer.md` (below its `---` line) and the team rules in `agents-team/AGENTS.md`, "Token and context budget" section only.

- **Coordinator:** the session named in `$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock`; SendMessage (load it with ToolSearch). Two messages at most: the GO, or a blocker or question with your recommendation.
- **Worktree and branch:** `.claude/worktrees/3-start-command`, `engineer/3-start-command` (already created off origin/main).
- **Read:** issue #3 (`gh issue view 3`); `docs/adr/0001-session-log-jsonl.md` (whole, 30 lines); `pomo/cli.py` `main()` only (`grep -n '^def ' pomo/cli.py`, then that range).
- **Writes:** `pomo/cli.py`, `pomo/timer.py`, `pomo/log.py`, `tests/test_start.py`, `tests/test_log.py`. The Designer (#4) is also changing `pomo/cli.py` (the output strings only): keep your edits there to the `start` subcommand and merge origin/main before the GO.
- **Orientation cap:** first edit within ~30k of your starting context; send the GO by ~200k.
- **Tests:** iterate with `python -m pytest -q tests/test_start.py tests/test_log.py`. Before the GO, merge origin/main once, then `python -m pytest -q` once, in the foreground.

## Task

`pomo start <minutes>` counts down in the terminal and, when the timer ends, appends one record to the session log (ADR 0001). Ctrl+C stops it and logs nothing.

Acceptance criteria:
- [ ] `pomo start 0.05` exits 0 after ~3 s and appends exactly one JSON line with `start`, `end`, `minutes` (`tests/test_start.py::test_logs_one_record`).
- [ ] Ctrl+C (KeyboardInterrupt) exits 130 and appends nothing (`test_interrupt_logs_nothing`).
- [ ] A corrupt line in the log is skipped with one warning on stderr (`tests/test_log.py::test_skips_corrupt_line`).
- [ ] The timer uses an injectable clock, so no test sleeps for real (`test_uses_fake_clock`).

Out of scope: colours and the progress line's look (#4), `pomo log` (#5).

Before the first edit and before the GO, chain `python3 agents-team/tools/check-token-burn.py` onto a call you make anyway; its summary line goes in the GO.

Push the branch (`git push -u origin engineer/3-start-command`), send the GO (branch, SHA, files, the pytest summary line, the token check line, what was not run), then exit.
