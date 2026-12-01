# Team hooks (optional)

`team_hooks.py` holds two PreToolUse guards and a SessionStart counter for rules in [AGENTS.md](../AGENTS.md) "Token and context budget" that prose alone did not keep. Each guard does nothing (exit 0, no output) unless the session's `cwd` is in a repo whose git common dir has `claude-locks/` (a repo this team runs in). They only read `tool_input`, plus `cwd`, `session_id` and `scratchpad_dir`. They deny or add context and never rewrite input, because a rewritten input (`updatedInput`) makes auto mode's classifier return "no verdict".

| Mode | Tool | Rule |
|---|---|---|
| `read` | Read | An image (.png/.jpg/.jpeg/.webp) with a long edge over 1600 px: deny, giving the resize command (`sips -Z 1200` on macOS, `ffmpeg` elsewhere) into the scratchpad. Pure-Python header parse, no PIL. |
| `merge` | Bash | `git merge … origin/main` off branch `main`: counted per session in `claude-locks/merges/<session id>`; from the 2nd one on, allow with the context "No chasing main". |
| `compact` | SessionStart, matcher `compact` | Counts a session's compactions in `claude-locks/compactions/<session id>`; from the 2nd on, tells a worker to push, write its resume point, message the coordinator and stop ("Second compaction = new session"). Sessions on branch `main` are left alone: coordinators compact in place. `session-size.py` flags NEW only on the heartbeat; this tells the worker the moment it happens. |

Test: `bash agents-team/hooks/test-hooks.sh` (each guard: blocked, allowed and non-repo cases; exit code = failures).

## Wiring (user `~/.claude/settings.json`)

Add these entries to the `hooks.PreToolUse` array (the `compact` one further down goes in `hooks.SessionStart`). All matching hooks run in parallel on the original input; a deny wins over another hook's rewrite. `test -f … || exit 0` keeps sessions whose checkout predates this file working, because a missing script would otherwise exit 2, which blocks the call.

```json
{
  "matcher": "Read",
  "hooks": [{"type": "command", "command": "f=\"$CLAUDE_PROJECT_DIR/agents-team/hooks/team_hooks.py\"; test -f \"$f\" && python3 -I \"$f\" read || exit 0"}]
},
{
  "matcher": "Bash",
  "hooks": [
    {"type": "command", "if": "Bash(*origin/main*)", "command": "f=\"$CLAUDE_PROJECT_DIR/agents-team/hooks/team_hooks.py\"; test -f \"$f\" && python3 -I \"$f\" merge || exit 0"}
  ]
}
```

In `hooks.SessionStart`:

```json
{
  "matcher": "compact",
  "hooks": [{"type": "command", "timeout": 15, "command": "f=\"$CLAUDE_PROJECT_DIR/agents-team/hooks/team_hooks.py\"; test -f \"$f\" && python3 -I \"$f\" compact || exit 0"}]
}
```

On Windows (Git Bash runs hook commands) use `python -I` in place of `python3 -I` if `python3` is not on PATH, and install `ffmpeg` for the resize command the `read` guard suggests.
