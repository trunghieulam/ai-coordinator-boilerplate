#!/usr/bin/env bash
# Dry run of stuck-workers.py on fixture panes and logs; no iTerm, nothing touched. Runs on macOS, Linux and Git Bash.
cd "$(dirname "$0")" || exit 1
py=python3; command -v python3 >/dev/null 2>&1 || py=python
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
command -v cygpath >/dev/null && d="$(cygpath -m "$d")"  # Windows Python cannot open MSYS /tmp paths
p="$d/proj/-x-demo--claude-worktrees-t"; mkdir -p "$p"
now=$(date +%s)
stamp() { date -r "$1" +%Y%m%d%H%M.%S 2>/dev/null || date -d "@$1" +%Y%m%d%H%M.%S; }  # BSD date, else GNU date
log() { printf '{"type":"agent-name","agentName":"%s"}\n%s\n' "$1" "$3" > "$p/$1.jsonl"; touch -t "$(stamp $((now - $2 * 60)))" "$p/$1.jsonl"; }
go='{"type":"assistant","message":{"content":[{"type":"tool_use","name":"SendMessage","input":{"to":"c","message":"GO #1: branch x"}}]}}'
ask='{"type":"assistant","message":{"content":[{"type":"tool_use","name":"SendMessage","input":{"to":"c","message":"Blocker: no GO yet"}}]}}'
log w-silent 45 "$ask"; log w-busy 3 "$ask"; log w-done 90 "$go"
printf 'T1.1\t/dev/ttys1\tclaude=1\tcoord (coordinator tab)\nT2.1\t/dev/ttys2\tclaude=2\tw-silent\nT2.2\t/dev/ttys3\tclaude=3\tw-busy\nT3.1\t/dev/ttys4\tclaude=4\tw-done\nT3.2\t/dev/ttys5\tclaude=none\tidle\nT4.1\t/dev/ttys6\tclaude=6\tw-gone\n' > "$d/panes"
out=$(TEAM_TRANSCRIPT_GLOB='*' "$py" -I stuck-workers.py 20 --panes "$d/panes" --projects "$d/proj" --now "$now"); echo "$out"
fail=0
want() { grep -Eq "$1" <<<"$out" || { echo "FAIL want: $1"; fail=1; }; }
want '^T2\.1 +w-silent +45m +no +STUCK$'
want '^T2\.2 +w-busy +3m +no +$'
want '^T3\.1 +w-done +90m +yes +$'
want '^T4\.1 +w-gone .*NOLOG$'
want '^1 stuck '
grep -q 'coord\|T3\.2' <<<"$out" && { echo "FAIL coordinator or empty pane listed"; fail=1; }
[ $fail = 0 ] && echo "stuck-workers tests passed"; exit $fail
