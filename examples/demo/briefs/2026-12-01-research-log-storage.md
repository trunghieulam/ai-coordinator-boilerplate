You are a research spike for pomo, a tiny Python 3.12 CLI focus timer (stdlib only, pytest) for macOS, Linux and Windows. Use the skill `mattpocock-skills:research`.

Question: where and in what format should pomo keep its log of finished sessions (#1)? The user's words: "I want something I can open in a text editor."

Read in the repo (read-only except your one output file):
- README.md, the "What it does" section only
- issue #3's acceptance criteria (`gh issue view 3`)

Research online from primary sources first: the Python docs for `json`, `csv` and `sqlite3`, the XDG Base Directory spec, Apple's and Microsoft's guidance on per-user app data folders. Then look at how two or three small CLI tools keep a local history. Challenge this draft rather than confirming it: "CSV in the home folder".

Deliver `docs/research/2026-12-01-session-log-storage.md`, the only file you create, with: a recommendation and its rationale; alternatives and trade-offs (a table: CSV, JSON Lines, SQLite); the concrete design (path per OS, one record's fields, what happens on a corrupt line); risks; how an agent can test it on macOS and Windows; sources with URLs. Keep it under 150 lines and return a 10-line summary as your final message. Do not message other sessions, edit other files, commit or push.
