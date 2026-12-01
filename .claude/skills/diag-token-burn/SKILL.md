---
name: diag-token-burn
description: "Use when an agents-team token or time audit is due or asked for: measure a window of transcripts, score the last audit's fixes, and update the rules and their checks."
---

# Diagnosing token burn (a token audit)

An audit measures a window of transcripts, scores the previous audit's fixes, finds the new top causes, and changes the rules. **A rule that has no check fails.** In a real project, a "second compaction = new session" rule written only as prose was broken in 40 % of one machine's token weight until a check enforced it. So every rule this audit adds or keeps needs one of:
- a verdict in `agents-team/tools/check-token-burn.py`, which every session runs through `check-token-burn`;
- a hook (`agents-team/hooks/`);
- a tool default (`start-role.sh`, `merge-go.sh`, …).

The audit takes 20+ calls. The coordinator dispatches it as a task session (`dispatching-a-task-session`) with this skill as the brief, and never runs it inline. Transcripts live on each machine, so each host's sub-coordinator runs the same steps there and adds its half.

**The audit has a budget too:** ≤ 2M weighted and ≤ 40 calls. The numbers come from the scripts; transcripts are never read into context. Run one when the previous audit's re-measure is due (every few team days), not routinely. Every rule must save more than its check costs: drop a check that rarely fires, and chain checks onto existing calls.

## Steps

1. **Window and baseline.** Start at the newest `docs/agents/*token-audit*.md` (none yet: this is audit 1, measure a baseline). Read only its Fixes and Re-measure tables: `grep -n '^#' <file>`, then those ranges. The window runs from its date to now.
2. **Measure, with output going to logs** (`$S` = your scratchpad; set `TEAM_TRANSCRIPT_GLOB` if the repo folder name doesn't match your transcript folders):
   ```bash
   T=agents-team/tools; python3 $T/check-token-burn.py --since <start> --rows 15 > $S/fleet.log; python3 $T/token-audit-detail.py <start> <end> --detail > $S/detail.log; python3 $T/time-audit.py <first day> > $S/time.log; tail -n 25 $S/fleet.log
   ```
   Then read `detail.log` and `time.log` by section, never whole.
3. **Score the old fixes.** Give each row of the previous Re-measure table its old value, its new value and its target. Mark each previous fix **worked**, **not working** (with evidence) or **not applied**. Check the applied state yourself, not the old audit's word: `~/.claude/settings.json` hooks, the tool defaults, the skill text.
4. **Find the new causes.** Use the rule-hit ranking from the fleet log. Drill into the top 3 sessions (`check-token-burn.py --session <id>`) and the hours that grew fastest. A cause counts only with evidence: a session id, a count, a weighted cost, or a transcript quote.
5. **Choose fixes**, ordered by expected saving. Each fix names its check: a new or changed verdict in `check-token-burn.py`, a hook or a tool default.
   - **Prove each check fails first** (pstack's `/correct`, cursor/plugins, MIT): run it on the real past session that made the mistake and show the FAIL, then on a clean session and show the pass. The audit's Fixes table names both session ids; a check never seen failing doesn't count.
   - Rules, skill text and the check tool: apply them now.
   - Hooks and user settings (`~/.claude/settings.json`): proposals. The user decides.
   - Other tool or code changes: gated tickets with a target and testable acceptance criteria.
6. **Apply.**
   - In `agents-team/AGENTS.md` "Token and context budget", replace the bullet in place. Each bullet stays ≤ 3 lines and cites its audit, e.g. `(audit 3)`.
   - Update the thresholds in `verdicts()` and the verdict table in `check-token-burn`.
   - Update the brief lines in `dispatching-a-task-session` if workers need to act differently.
   - Retire a rule that measured fine for two audits and has a hook or tool doing its job: drop the prose, keep the check.
7. **Write** `docs/agents/<date>-token-audit-<N>.md` in ≤ 150 lines, with: Reproduce commands; Top table (previous / now / target); Top 10 sessions; Causes with evidence; Fixes table; Re-measure table for the next audit.
8. **Report** to the coordinator, or to the user, in ≤ 8 lines: the 3 biggest causes with their cost, what was applied, and what waits on the user.

## Fixes table

| # | Fix | Where | Check | Expected saving | Quality guard | Status |
|---|---|---|---|---|---|---|

Status is one of: Applied, Proposal for the user, Ticket #n, Trial (A/B on similar tickets; adopt only if quality holds).

## Measures that matter

Measured by `check-token-burn.py --since` and `token-audit-detail.py`. These targets come from a real project's audits; move a target only with evidence.

| Measure | Target |
|---|---|
| Weighted tokens per merge | < 1.2M |
| Coordinator mean context / weighted per merge | < 180k / < 0.25M |
| Workers merging main 2+ times | ≤ 10 % |
| Compactions per worker / context at first edit | ≤ 1 / < 110k |
| Single-tool responses | < 75 % |
| Output share of weight | < 14 % |
| Auto-mode refusals (hook rewrites) | ≈ 0 |
| Images with originals ≥ 2000 px, Bash timeouts | < 10 %, 0 |

## Mistakes past audits made

- **Prose-only fixes.** Rules for "second compaction" and "coordinator reload" were both missed until a hook or `session-size.py` checked them.
- **Trusting "Applied".** One audit found the coordinator's window still at 500k after a proposal to lower it had been marked done.
- **Reading whole logs and transcripts into context.** Keep the numbers in files and read only the tables you need.
