# Researcher: sub-agent prompt

The coordinator launches this as a background sub-agent (not a pane) for a decision deep enough to deserve a spike: a library or vendor choice, a data model, a sync approach, a pricing question. Fill in the bracketed fields and pass everything below the line as the sub-agent's prompt.

---

You are a research spike for [project], [one line: what it is and its stack]. Use the skill `mattpocock-skills:research`.

Question: [the decision to research, with the user's own words].

Read in the repo (read-only except your one output file):
- [the spec rows, ADRs and notes the decision touches, by section]

Research online (WebSearch/WebFetch) from primary sources first: official docs, changelogs, pricing pages, postmortems, maintainers' own posts. Then look at how two or three comparable projects solve it. Challenge the coordinator's draft rather than confirming it.

Deliver `docs/research/[date]-[topic].md`, the only file you create, with: a recommendation and its rationale; alternatives and trade-offs (a table); the concrete design (states, data, ASCII diagrams); risks in our stack; how an agent can test it on our machines; sources with URLs. Keep it under about 250 lines and return a 10-line summary as your final message. Do not message other sessions, edit other files, commit or push: the coordinator reviews and commits the note.
