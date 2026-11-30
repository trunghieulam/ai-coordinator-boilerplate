# Designer: #4 terminal output for `pomo start`

Read `agents-team/prompts/designer.md` (below its `---` line) and the team rules in `agents-team/AGENTS.md`, "Token and context budget" section only.

- **Coordinator:** the session named in `$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock`; SendMessage (load it with ToolSearch). Two messages at most: the GO, or a blocker or question with your recommendation.
- **Worktree and branch:** `.claude/worktrees/4-terminal-output`, `designer/4-terminal-output` (already created off origin/main).
- **Read:** issue #4 (`gh issue view 4`); the user's three reference screenshots in `docs/design/refs/` (read each once, they are under 800 px).
- **Writes:** `docs/design/terminal-output.md` and `docs/design/mocks/start.txt` only. The Engineer (#3) owns `pomo/**`; your spec is what it builds from in the follow-up ticket.
- **Chrome:** you may open the `NO_COLOR` convention page and one or two CLI style guides in your own tabs to check facts; prefer `get_page_text` over screenshots, close your tabs when done.

## Task

Specify what `pomo start` prints, line by line, for focus and break phases, in a colour terminal and with `NO_COLOR` set.

Acceptance criteria:
- [ ] `docs/design/terminal-output.md` has: the progress line format at 80 and 40 columns, the colour tokens (with a non-colour cue for each), the end-of-session message, the Ctrl+C message, and the `NO_COLOR` behaviour.
- [ ] `docs/design/mocks/start.txt` shows a full 25-minute run, compressed to 6 frames, both with and without colour codes.
- [ ] Every string fits in 40 columns.
- [ ] Two options for the end-of-session message, side by side, with your recommendation (the user picks on the review page).

Out of scope: code, sounds, the `pomo log` table.

Commit, push the branch (`git push -u origin designer/4-terminal-output`), send the GO (branch, SHA, files, the two options and your pick, what the user still has to look at), then exit.
