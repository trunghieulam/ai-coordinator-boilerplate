#!/usr/bin/env bash
# check-token-burn.py verdicts on fixture transcripts; nothing outside a temp dir is read.
cd "$(dirname "$0")" || exit 1
py=python3; command -v python3 >/dev/null 2>&1 || py=python
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
command -v cygpath >/dev/null && d="$(cygpath -m "$d")"  # Windows Python cannot open MSYS /tmp paths
# The fixture writer is a .py file: some hosts block code piped into an interpreter.
cat > "$d/fixtures.py" <<'EOF'
import json, os, sys
root = sys.argv[1]
def log(folder, sid, calls, comp=0):
    os.makedirs(f'{root}/{folder}', exist_ok=True)
    with open(f'{root}/{folder}/{sid}.jsonl', 'w') as f:
        for i, (cmd, refused) in enumerate(calls):
            u = {'input_tokens': 1, 'cache_read_input_tokens': 50000, 'cache_creation_input_tokens': 100, 'output_tokens': 50}
            f.write(json.dumps({'type': 'assistant', 'timestamp': '2026-11-23T01:00:00Z', 'message': {'id': f'm{i}', 'usage': u,
                    'content': [{'type': 'tool_use', 'id': f't{i}', 'name': 'Bash', 'input': {'command': cmd}}]}}) + '\n')
            t = 'The server-side auto mode classifier gave no verdict for Bash: a hook changed this call' if refused else 'ok'
            f.write(json.dumps({'type': 'user', 'message': {'content': [{'type': 'tool_result', 'tool_use_id': f't{i}', 'is_error': refused, 'content': t}]}}) + '\n')
        for _ in range(comp):
            f.write(json.dumps({'isCompactSummary': True}) + '\n')
W, C = '-x-demo--claude-worktrees-t1', '-x-demo'
log(W, 'aaaa0001', [('cat a.py; git status | grep x', True), ('cat a.py; git status | grep x', False)] * 5)
log(W, 'aaaa0002', [('rtk read a.py; rtk git status; /bin/ls', False)] * 3)
log(W, 'aaaa0003', [('rtk git status', False)], comp=2)
log(W, 'aaaa0004', [('rtk read a.py; head -5 b.py', True), ('rtk read a.py; sed -n 1,5p b.py', False)] * 5)
verify = 'bash agents-team/tools/merge-go.sh engineer/7-x abc1234 > $S/log 2>&1'
log(C, 'cccc0001', [(verify, True), (verify, False), (verify, False), ('rtk git push', False)], comp=3)
EOF
"$py" -I "$d/fixtures.py" "$d"
run() { TEAM_TRANSCRIPTS="$d" "$py" -I check-token-burn.py --session "$1"; }
fail=0
want() { grep -Eq "$2" <<<"$1" || { echo "FAIL want: $2"; echo "$1"; fail=1; }; }
nope() { grep -Eq "$2" <<<"$1" && { echo "FAIL unwanted: $2"; echo "$1"; fail=1; }; }
o=$(run aaaa0001); want "$o" '^FAIL no hook-rewritten calls: 5 refusals'; want "$o" 'cat 5'; want "$o" 'git 5'; nope "$o" 'grep 5'
o=$(run aaaa0002); nope "$o" 'hook-rewritten'
o=$(run aaaa0004); want "$o" '5 in a later segment\): head 5'
want "$(run aaaa0001)" '0 in a later segment'
o=$(run aaaa0003); want "$o" '^FAIL second compaction'
o=$(run cccc0001); nope "$o" 'second compaction'; want "$o" '^WARN one verify per GO: 1 extra merge-go runs on 1 GOs'
[ $fail = 0 ] && echo "check-token-burn tests passed"; exit $fail
