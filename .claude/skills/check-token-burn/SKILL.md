---
name: check-token-burn
description: Use when an agents-team session needs the meaning of a check-token-burn.py FAIL or WARN, or the command forms a rewrite hook leaves alone.
---

# Checking your own token burn

The rules live in "Token and context budget" in `agents-team/AGENTS.md`. This check reads your own transcript and tells you which ones you are breaking. It prints every FAIL plus the top 3 WARNs, at most 6 lines.

```bash
python3 agents-team/tools/check-token-burn.py
```

It finds your session through `$CLAUDE_CODE_SESSION_ID`, else the newest transcript for the current folder; `--session <id prefix>` picks one. A main-checkout session is judged as the coordinator, a worktree session as a worker.

## Keeping the check cheap

- **Never a call of its own.** Chain it onto a call you make anyway: `…; python3 agents-team/tools/check-token-burn.py`. A separate call re-reads your whole context (about 12k weighted at 120k).
- **Don't load this skill to run the check.** Each verdict line carries its own fix. Open the skill only for a verdict you don't understand.
- **At most 3 times per ticket**, at the points below.

## When

- After orientation, before the first edit. Context at the first edit should be under 110k.
- Before the GO. Put one line in the GO: `token check: 0 FAIL, 1 WARN (three reads)`.
- After any compaction.
- Coordinator: in every heartbeat, in the same command as `session-size.py`.

## Acting on the verdicts

You can't change past calls. Change the next ones.

| Verdict | Do now |
|---|---|
| FAIL second compaction (workers) | Stop taking work. Push, write a 3-line resume point and message the coordinator. |
| FAIL coordinator compacts at 300k | Update HANDOFF, then `/compact` in place at this pause; never a new coordinator session. |
| FAIL no chasing main | Don't merge main again. Send the GO; the coordinator's verify gates the merged tree. |
| FAIL (5+) / WARN no hook-rewritten calls | The verdict names the commands that were rewritten; write the forms your hook leaves alone (below). Every refusal is a round trip that re-reads your whole context. |
| WARN one verify per GO | Push the verified merge before you build the next; stack GOs that wait together into one `--train`. |
| WARN three reads, then plan | Write down the functions you need, then read those ranges once. |
| WARN move code with a script | Cut and move code with `sed` or Python; never retype it through Write (output tokens weigh 5x). |
| WARN images | Build one ≤ 1600 px contact sheet; a sub-agent scores it; you read at most 3 images yourself. |
| WARN bound every output | Add `\| tail -n 40`, a targeted grep, or Read with offset/limit. |
| WARN two messages per ticket | Only the GO, or a blocker or question. No "starting" or "ack" messages. |
| WARN ticket > 2.5M | Narrow the scope. Ask the coordinator to split the rest into a new ticket. |
| WARN coordinator runs no heavy jobs | Hand builds, renders and benchmarks to a task session or a log-only script. |

## Optional: command-rewriting hooks (e.g. rtk)

Skip this section unless your machines run a PreToolUse hook that rewrites Bash commands, such as rtk. Under auto mode, a call that such a hook rewrites is refused and has to be re-sent. In a real project this cost 1,011 refusals (~10M weighted tokens) in four days, 82 % of them in a later segment after a clean first one. Write the rewritten form yourself:

| Instead of | Write (rtk) |
|---|---|
| `cat f` / `head -n 40 f` / `tail -n 20 f` | `rtk read f` / `rtk read f --max-lines 40` / `rtk read f --tail-lines 20` (`sed -n a,bp f` passes unchanged) |
| `grep …` / `rg …` | `rtk grep …` |
| `git …`, `gh …`, `find …`, `wc …`, `diff …` | `rtk git …`, `rtk gh …`, `rtk find …`, `rtk wc …`, `rtk diff …` |
| `ls d` | `/bin/ls d` (`rtk ls` can hide entries) |

The hook rewrites only the command that starts a segment, so **every** segment after `;`, `&&` or `||` needs the form. After a pipe, keep plain `grep`/`head`: `rtk grep` ignores stdin and searches the whole tree. `sed -n a,bp`, `awk`, `python3` and anything inside `$(…)` pass through unchanged. Not sure? `rtk hook check "<cmd>"` prints the rewrite without a refusal. When the output feeds a file or another tool, use `rtk proxy` (`rtk proxy git diff > p.patch`, `rtk proxy git show <ref>:<img>.png > x.png`): rtk filters what it prints, so a patch comes out altered and an image won't open.
