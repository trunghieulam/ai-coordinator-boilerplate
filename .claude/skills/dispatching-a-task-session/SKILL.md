---
name: dispatching-a-task-session
description: Use when the agents-team coordinator starts a one-off worker session (a spike, a second Engineer on a side issue, any role without a HANDOFF block), writes its brief, or closes one that has finished.
---

# Dispatching a task session (coordinator)

A task session is a worker with one brief and no HANDOFF block: it reads its brief, sends one GO, and exits. Use it for parallel side work (a second Engineer on an independent issue, a spike, a write-up). Standing roles use `restarting-the-agents-team`. One ticket per session is the single biggest token saver: in another project it cut the median engineer session from 7.4M to 0.9M weighted tokens.

## Steps

1. **Pick work that merges cleanly beside the running sessions.** A new folder or file, small hooks in shared files, a docs-only note. **File lanes:** tickets that edit the same big file (over ~400 lines) or the same golden/snapshot test share a lane: at most 2 in flight, dispatched in merge order. Each brief names its `Writes:` files and the files a sibling session is also changing, so the worker keeps its edits there small.
   **Big tickets get two briefs:** build + evidence, then write-up + GO; or name the phase-2 resume point in the brief. Image-heavy loops (capture, judge, fix) overflow one session fastest: every image the worker Reads stays in its context. In a real project five of six such tickets hit their 2nd compaction before the GO. So their brief says: the worker never Reads a full-size capture (a sub-agent scores the contact sheets), reads at most one ≤ 1000 px crop per round, and the ticket is cut into phase 1 (build and capture setup) and phase 2 (the look rounds).
   **Already done?** Before the brief: `git log --oneline origin/main --grep="#<n>"`, `git branch -a --list "*<n>-*"` and the issue's last comment. A merge or a branch means don't re-dispatch; a "merged, waiting for the user's look" issue is `ready-for-human`, not queued work.
   **Ticket gate.** Grill the issue with `mattpocock-skills:grilling`, playing both sides: look facts up in the code and specs; on autopilot answer each decision with the recommendation and log it as "Autopilot decision (veto-able)". When nothing is open, the issue body has: **Target** (one observable result), **Spec** (section), **Acceptance criteria** (`- [ ]` items, each checkable by a named test, capture or command), **Out of scope**, **User steps**. A tracker or epic never runs; split it into tickets that pass the gate.
2. **Write the brief** at `agents-team/briefs/<date>-<topic>.md`, in this order:
   - the role prompt to read (`agents-team/prompts/<role>.md`) and the team rules;
   - how to reach the coordinator (`coordinator.lock`, SendMessage);
   - AUTOPILOT, when it is on: questions go to the coordinator with a recommendation;
   - the worktree and branch;
   - the issue and what to read, by section (`spec §3.2`, `parser.ts` `parseArgs`), never "read the spec": in a real project whole-spec reads took tickets to 85-164k tokens before their first edit. For a file over ~300 lines name its functions or line ranges; for images name the 2-3 that matter;
   - an orientation cap **relative to the session's start**: "first edit within ~30k of your starting context; stop and send the GO by ~200k". A session already starts at 40-60k (system prompt, CLAUDE.md, skills and tool lists), so an absolute "by 40k" cap is broken at the first call and gets ignored;
   - the test filter for iterating; the full suite runs once before the GO, after one `origin/main` merge (no re-merge when main moves);
   - the task and its acceptance criteria, including any gate (performance, size) known now; a gate added mid-ticket becomes a follow-up ticket unless it blocks the GO;
   - what stays the user's (accounts, money, publishing, deploys);
   - if your machines use a command-rewriting hook under auto mode (e.g. rtk): the forms it leaves alone, for every Bash segment (the first calls run before AGENTS.md is read);
   - work on a shared machine resource (a GPU, a device, an emulator): "wrap every run in `bash agents-team/tools/run-locked.sh <resource> <cmd…>`; never mkdir or rmdir a lock by hand". Briefs that spelled out mkdir/rmdir freed a sibling's lock twice in one day; a brief copied from an older one inherits its lock line, so fix the older one too;
   - "chain `python3 agents-team/tools/check-token-burn.py` onto an existing call before the first edit and before the GO (never its own call); its summary line goes in the GO";
   - the GO evidence, and "push the branch (`git push -u origin <branch>`) before the GO";
   - "then exit".

   The word "chrome" anywhere in the brief makes start-role.sh add `--chrome`; leave it out unless the session drives the browser (check: `grep -ci chrome <brief>` → 0). A brief without "chrome" or "mcp" also starts with `--strict-mcp-config`, which saves the MCP tool lists on every call. Browser sessions fill up on screenshots: the brief says to prefer `get_page_text`, `find` and `read_page`, and gives one paid or long job per session.
3. **Commit the brief to main** (the session reads it from its worktree), then create the worktree off the new main, from the repo root: `git -C "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" worktree add -q .claude/worktrees/<name> -b <role>/<issue>-<topic> origin/main`.
4. **Start it**: `[TEAM_ROLE_MODEL=<model>] bash agents-team/tools/start-in-tab.sh "task .claude/worktrees/<name> .claude/worktrees/<name>/agents-team/briefs/<file>.md"`. Pass the brief's path inside the new worktree (repo-root-relative works on both hosts; the main checkout may lag main while the user has files open there). The session is named `<prefix>-task-<brief basename>`; reply to the `from=` of its first message.
5. **Record it** in the HANDOFF Coordinator block: session name, pane, worktree, branch, brief, and what its GO merges (e.g. "only the note commit").
6. **When its GO arrives**: merge with `merging-a-go`, then close its pane (`bash agents-team/tools/list-panes.sh`, then `bash agents-team/tools/close-pane.sh <key>`). A finished session often stays open and idle after saying "exiting". Match the pane by its full session name (`grep -- "-<issue>-<topic>$"`), never a bare issue number: "202" also matches every "2026-…" name. Fill the freed slot from the queue.

## Model

The default model for engineering briefs. A cheaper model (`TEAM_ROLE_MODEL=…`) for mechanical briefs: browser driving, downloads, scripted checks, re-running known captures. The strongest model for direction and judgement work and for code in hot files. Leave `TEAM_ROLE_EFFORT` unset by default: a trial of medium effort on task sessions saved nothing. A background Researcher is a coordinator sub-agent (`agents-team/prompts/researcher.md`), not a pane: it writes one note into the coordinator's checkout, and the coordinator reviews and commits it.
