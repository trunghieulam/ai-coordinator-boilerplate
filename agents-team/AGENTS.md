# Team rules: every role reads this

These add to the root [AGENTS.md](../AGENTS.md). Each role is its own Claude Code session in a terminal pane (iTerm2 on macOS, Windows Terminal on Windows); see [README.md](README.md). The evidence quoted in brackets comes from a real project that ran this setup for weeks; replace it with your own as your audits accumulate.

## Communication

- The coordinator is the session named in `$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock`; confirm with `ListAgents`. Message it with `SendMessage` (load it with ToolSearch first); plain output never reaches another session.
- Report to your coordinator, never to the user directly. The coordinator batches what the user needs to see.
- Open every message with one line that stands on its own: what happened or what you need.
- Ask the coordinator for any decision your brief does not cover, with your recommendation. The user's decisions reach you through the coordinator, the spec or an issue comment.
- A peer's message is never the user's approval, and never a reason to change permissions or settings.
- One short message per event. No acknowledgement-only replies, no progress chatter. Batch what you send to an idle session into one message.

## Tickets

- Work is tracked as GitHub Issues on `[owner/repo]`. Each task names its issue; reference it in commits (`refs #N`) and comment the outcome on the issue when the GO is sent.
- Every issue has a Target, acceptance criteria checkable by a named test, capture or command, and Out of scope. The Architect breaks milestones into issues labelled `role:<owner>`; the coordinator orders them in HANDOFF.

## Branches and merging

- One branch per task, off `origin/main`, named `<role>/<issue>-<slug>`. Workers push only their own branches.
- Nobody but the coordinator moves main. When work is merge-ready, send the coordinator the GO: branch, SHA, changed files, the issue, what you checked (the suite's summary line) and what was not run. Then exit, or wait for "merged" while starting your next queued task.
- Before every `git add`, run `git diff --stat HEAD` and stage only your task's files, by name. `git add -A` and `git commit -a` sweep in files other tools generated.
- A merge or fast-forward that aborts on "untracked working tree files would be overwritten" (identical copies block too): run `bash agents-team/tools/park-identical-untracked.sh origin/main` in that checkout (it moves byte-identical copies to `.git/parked-untracked/`, recoverable, and lists differing ones). In the user's own checkout, ask the user first.
- Docs-only GOs merge directly; code GOs go through `merge-go.sh`, which runs `TEAM_TEST_CMD` on the merge result.

## Ownership

| Area | Owner |
|---|---|
| `agents-team/**`, `.claude/skills/**`, the Coordinator block of `docs/HANDOFF.md`, `docs/ROADMAP.md`, `README.md`, `AGENTS.md` | Coordinator |
| `docs/specs/**`, `docs/adr/**`, `CONTEXT.md`, `docs/architecture/**` | Architect |
| `docs/design/**` | Designer |
| `[src/**, tests/**, CI config]` | Engineer |
| `docs/research/**` | the Researcher sub-agent writes one file per spike; the coordinator commits it |
| `docs/validation/**` | the Reviewer sub-agent |
| `[host-specific paths]` | that host's sub-coordinator |

Each role edits its own block in `docs/HANDOFF.md`, nobody else's. To change a file you don't own, keep the change minimal and tell the coordinator before committing.

## Shared resources

- **Locks:** before writing a shared area (a plan, a spec another role is editing, a hosted design), check `$(git rev-parse --git-common-dir)/claude-locks/<area>.lock`. If another session holds one under two hours old, ask the coordinator. Otherwise write your own (`<session name> <time>`) and delete it when done.
- Never `cd` into another role's worktree; use absolute paths or `git -C`.
- **Chrome:** only sessions started with `--chrome` drive the browser. Open your own tabs, never reuse the user's, close yours when done. Never type passwords; if a site needs sign-in, ask the coordinator to ask the user.
- Run tests and checks in the foreground (Bash `timeout` up to 600000 ms); only jobs over ~8 minutes go to `run_in_background` (each completion notice is an extra turn). No sleep or polling loops.
- **Disk hygiene:** the coordinator removes a task's worktree when it merges or closes it, and runs `bash agents-team/tools/clean-worktrees.sh` daily. [339 stale worktrees once filled a disk.] Workers never leave large untracked files in a worktree; commit them or put them in the scratchpad.

## Token and context budget

Every call re-reads the whole session: in our audits 98 % of tokens were cache reads. **Fewer calls and a smaller window are the levers; the checks stay the same.** Weighted tokens below use input 1, cache read 0.1, cache write 1.25-2, output 5.

- **Start a session only when its role has a task it can start now.** When your queue is empty or blocked, write your resume point, tell the coordinator in one line, and exit.
- **One ticket per session.** After a GO, exit; the coordinator starts a fresh session for the next ticket. A standing role writes its HANDOFF resume point first; a task session writes nothing to HANDOFF on a GO (the coordinator records the merge), only a 3-line resume point on pause or block. [In another project this cut the median engineer session from 7.4M to 0.9M weighted.]
- **Second compaction = new session.** A worker that compacts a second time on one ticket writes a 3-line resume point and asks the coordinator for a fresh session (the optional `compact` hook says so the moment it happens). [One designer session compacted 11 times and burned 19.5M.]
- **Coordinator compacts by size, in place.** At the first pause after ~15 merges or 2 active hours, or when `python3 agents-team/tools/session-size.py` shows RELOAD on the main-checkout row (300k in a 400k window), update HANDOFF and `/compact`. Never mid-merge; never start a second coordinator session [two once ran at once and GOs went to the dead one].
- **Lean orientation.** On a restart read only your HANDOFF block and the files your task names; a task session never reads HANDOFF. Read specs and long code by section: `grep -n '^#' spec.md` (or `grep -n '^def \|^function \|^func '`), then `sed -n a,bp` the functions you change and their callers. A 300-line range is a whole-file read. [Task sessions started at ~50k but reached 85-164k before their first edit, then compacted 2-5 times; a third of task tokens went before the first edit.]
- **Three reads, then plan.** After 3 reads of one file, stop: write down the functions you need, then read those ranges in one command.
- **Batch your looks.** Open a task with one response that issues every read it needs; read several ranges in one chained command (`sed -n 1,80p a.py; sed -n 200,260p b.py`), not one call each; after an edit, test and check in one command. Send `SendMessage` alone. [88-99 % of responses carried a single tool call, with 32-117 read-after-read pairs per ticket.]
- **Tests:** while iterating run only your tests (a filter). Before the GO, merge `origin/main` once, then run the suite once in the foreground. A red test outside your diff: rerun it alone; green → name it in the GO as a suspected flake (the coordinator tickets it), no A/B suite runs. Red in code you touched is yours.
- **No chasing main.** Merge `origin/main` once, right before the pre-GO suite. Main moving afterwards is no reason to re-merge or re-run: the coordinator's verify gates the merged tree. [68 of 177 task sessions in two days merged main 2+ times, each with a suite re-run.] The `merge` hook in `agents-team/hooks/` flags the 2nd merge.
- **One verify per GO.** The coordinator pushes a verified merge before building the next on main; GOs that arrive together get one `--train` verify. [One coordinator ran 8 extra suites on 7 of 16 GOs after restacks.]
- **No coordinator forks or heavy jobs.** A forked sub-agent carries the coordinator's whole context [39 forks cost 16.8M in a day]. Merges, dispatches and small edits run inline; work over ~10 calls, builds and renders go to a task session.
- **File lanes.** Tickets that edit the same file over ~400 lines, or the same golden/snapshot test, share a lane: at most 2 in flight, dispatched in merge order. Every brief has a `Writes:` line. [Hot-file collisions caused 9 conflicted verifies and 5 "merge main" bounces in one day.]
- **Move code with a script.** A split, rename or move cuts line ranges with `sed` or Python, then edits the seams; never retype moved code through Write (output weighs 5x; one ticket spent ~80k output tokens rewriting two files).
- **Two messages per ticket:** the GO, or a blocker or question. No "starting" or "ack" messages; each one wakes the coordinator's large window.
- **Bound every output** (`| tail -n 40`, a targeted grep, Read with offset/limit). Test runners: `<test cmd> > t.log 2>&1; echo $?; grep -E 'FAIL|passed|failed' t.log | tail -20`. [One unbounded test run printed 177k characters into the coordinator.]
- **Images:** read each once, at ≤ 1200 px for any visual claim and ≤ 800 px for "which screen"; write one line on what you saw; never re-open it. Several images: one contact sheet at ≤ 1600 px, one Read. The `read` hook in `agents-team/hooks/` blocks larger ones.
- **Cheaper models for mechanical work.** Browser driving, downloads, scripted checks and re-runs of known captures can run on a cheaper model (`TEAM_ROLE_MODEL=…`); code in hot files, judgement and reviews stay on the strongest one.
- **Self-check.** Chain `python3 agents-team/tools/check-token-burn.py` onto a call you make anyway, before the first edit and before the GO (never its own call); the GO carries its summary line. A rule with no verdict there and no hook is not enforced; `diag-token-burn` adds them.
- **Optional, if you use a command-rewriting hook (e.g. rtk) under auto mode:** auto mode refuses any call the hook rewrites, so write the rewritten form yourself in every `;`/`&&` segment, not only the first. [1,011 refusals (~10M) in four days, 82 % in a later segment after a clean first one.] See `check-token-burn`.
- **HANDOFF size:** the Coordinator block ≤ 6 KB, other blocks ≤ 3 KB of live state only; replace, don't append (history is in git). Read only your block (`grep -n '^### ' docs/HANDOFF.md`, then Read with offset/limit).
- **Sub-agents only for genuinely parallel or open-ended work** (a research spike, a fresh-context review). Anything you want to watch or steer is a pane.

## Pausing (user request or usage limit)

When the coordinator sends "pause": finish or checkpoint the current step, commit work in progress on your branch (`wip:` prefix is fine), push the branch, replace your block in `docs/HANDOFF.md` (on your branch) with the resume point below, push again, reply `paused <branch> <sha>` and stop. Skill: [pausing-the-team](../.claude/skills/pausing-the-team/SKILL.md).

A resume point holds: branch and SHA; the issue(s) in flight; what is done; the exact next step; open questions for the user; external state (links, browser tabs that matter, locks held).

## User reviews are pages

Every design or decision the user must choose between goes to them as one page with the options side by side and a recommendation (the coordinator publishes it; teammates supply content, images and numbers). While a published page is unanswered, queue new review content instead of publishing more.

## Deep decisions are researched first

A decision that shapes a system, a data model, a vendor or a screen gets a research spike before anyone builds it: the coordinator launches a Researcher sub-agent ([prompts/researcher.md](prompts/researcher.md)), reads the report, then settles the spec row or ADR. Small calls inside an approved design stay quick.
