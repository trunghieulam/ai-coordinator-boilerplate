# Handoff

Each role replaces its own block in place when it stops (history lives in git). The Coordinator block stays ≤ 6 KB, every other block ≤ 3 KB of live state. Read only your block: `grep -n '^### ' docs/HANDOFF.md`, then that range.

## Current resume points

### Coordinator ([prefix]-coordinator, [main machine])

**[ACTIVE | PAUSED <date time> | AUTOPILOT since <date time>, the user's words]**
- Queue, in order: [#n title (role, branch or "not started")].
- Pending GOs: [branch SHA, what it merges].
- Live sessions: [name, pane key, worktree, brief].
- Waiting on the user: [question, recommendation, issue].
- External state: [links to review pages or hosted designs and their status].

### [Host] sub-coordinator ([prefix]-[host]-coordinator, [machine])

**Resume point ([date time], [session name]): [one-line state]**
- Lane: [what this machine runs].
- In flight: [branch SHA, issue].
- Next step: [the exact first action].
- Missing on this machine: [tools, logins, disk].

### Architect

**Resume point ([date time], [session name]): [one-line state]**
- Branch and SHA; issue(s) in flight.
- Done so far: [files, links].
- Next step: [the exact first action].
- Open questions for the user: [question, recommendation].

### Designer

**Resume point ([date time], [session name]): [one-line state]**
- Branch and SHA; issue(s) in flight.
- Done so far: [files, links].
- Next step: [the exact first action].
- External state: [hosted designs and which parts are done; browser tabs that matter].

### Engineer

**Resume point ([date time], [session name]): [one-line state]**
- Branch and SHA; issue(s) in flight.
- Done so far: [files, test summary].
- Next step: [the exact first action].
