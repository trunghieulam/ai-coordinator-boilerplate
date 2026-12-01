#!/usr/bin/env bash
# Script test for team_hooks.py: a blocked, an allowed and a non-repo case per hook.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hook="$here/team_hooks.py"
py=python3; command -v python3 >/dev/null 2>&1 || py=python
t="$(mktemp -d)"; command -v cygpath >/dev/null && t="$(cygpath -m "$t")"  # Windows Python cannot open MSYS /tmp paths
trap 'rm -rf "$t"' EXIT
fails=0

git init -q -b main "$t/repo" && git -C "$t/repo" -c user.name=t -c user.email=nobody commit -q --allow-empty -m init
git -C "$t/repo" worktree add -q -b feat "$t/wt" 2>/dev/null
mkdir -p "$t/repo/.git/claude-locks" "$t/plain" "$t/scratch"

# Fixture images, written by a .py file (some hosts block code piped into "python -").
cat > "$t/fixtures.py" <<'EOF'
import sys, struct
t = sys.argv[1]
def png(p, w, h):
    open(p, "wb").write(b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">II", w, h) + b"\x08\x02\x00\x00\x00")
def jpg(p, w, h):
    app0 = b"\xff\xe0" + struct.pack(">H", 16) + b"JFIF\x00" + b"\x00" * 9
    sof = b"\xff\xc0" + struct.pack(">HBHHB", 17, 8, h, w, 3) + b"\x00" * 9
    open(p, "wb").write(b"\xff\xd8" + app0 + sof + b"\xff\xd9")
def webp(p, w, h):
    body = b"VP8X" + struct.pack("<I", 10) + b"\x00" * 4 + (w - 1).to_bytes(3, "little") + (h - 1).to_bytes(3, "little")
    open(p, "wb").write(b"RIFF" + struct.pack("<I", 4 + len(body)) + b"WEBP" + body)
png(t + "/big.png", 3000, 2000); png(t + "/small.png", 1200, 800)
jpg(t + "/big.jpg", 1000, 2400); webp(t + "/big.webp", 2048, 1024)
EOF
"$py" -I "$t/fixtures.py" "$t"

run() {  # run <mode> <cwd> <sid> <tool_input json>
  printf '{"session_id":"%s","cwd":"%s","scratchpad_dir":"%s","tool_name":"x","tool_input":%s}' \
    "$3" "$2" "$t/scratch" "$4" | "$py" -I "$hook" "$1"
}
expect() {  # expect <label> <deny|context|none> <output>
  local got=none
  case "$3" in *'"deny"'*) got=deny ;; *additionalContext*) got=context ;; esac
  if [ "$got" = "$2" ]; then echo "PASS  $1 -> $got"; else echo "FAIL  $1 -> $got (want $2): $3"; fails=$((fails + 1)); fi
}
cmd() { "$py" -I -c 'import json,sys; print(json.dumps({"command": sys.argv[1]}))' "$1"; }
fp() { "$py" -I -c 'import json,sys; print(json.dumps({"file_path": sys.argv[1]}))' "$1"; }

echo "--- 1. image size"
out=$(run read "$t/wt" s1 "$(fp "$t/big.png")"); expect "Read 3000x2000 png in repo" deny "$out"
echo "      reason: $(printf '%s' "$out" | "$py" -I -c 'import json,sys; print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecisionReason"])')"
expect "Read 1000x2400 jpg in repo" deny "$(run read "$t/wt" s1 "$(fp "$t/big.jpg")")"
expect "Read 2048x1024 webp in repo" deny "$(run read "$t/wt" s1 "$(fp "$t/big.webp")")"
expect "Read 1200x800 png in repo" none "$(run read "$t/wt" s1 "$(fp "$t/small.png")")"
expect "Read 3000x2000 png, non-repo cwd" none "$(run read "$t/plain" s1 "$(fp "$t/big.png")")"


echo "--- 2. chasing main"
m=$(cmd 'git fetch -q && git merge --no-edit origin/main 2>&1 | tail -3')
expect "1st merge origin/main" none "$(run bash "$t/wt" s2 "$m")"
expect "merge-base origin/main (not a merge)" none "$(run bash "$t/wt" s2 "$(cmd 'git merge-base origin/main HEAD')")"
expect "2nd merge origin/main" context "$(run bash "$t/wt" s2 "$m")"
expect "other session's 1st merge" none "$(run bash "$t/wt" s3 "$m")"
expect "on branch main (coordinator)" none "$(run bash "$t/repo" s4 "$m")"
expect "on branch main again" none "$(run bash "$t/repo" s4 "$m")"
run bash "$t/plain" s5 "$m" >/dev/null; run bash "$t/plain" s5 "$m" >/dev/null
expect "2nd merge, non-repo cwd" none "$(run bash "$t/plain" s5 "$m")"
echo "      counters: $(cd "$t/repo/.git/claude-locks/merges" && for f in *; do printf '%s=%s ' "$f" "$(cat "$f")"; done)"

echo "--- 3. compactions"
sstart() {  # sstart <cwd> <sid> <source>: a SessionStart hook input
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"SessionStart","source":"%s"}' "$2" "$1" "$3" | "$py" -I "$hook" compact
}
expect "worker, 1st compaction" none "$(sstart "$t/wt" c1 compact)"
expect "worker, startup (not a compaction)" none "$(sstart "$t/wt" c1 startup)"
out=$(sstart "$t/wt" c1 compact); expect "worker, 2nd compaction" context "$out"
case "$out" in *'"SessionStart"'*) echo "PASS  event name SessionStart";; *) echo "FAIL  event name: $out"; fails=$((fails + 1));; esac
expect "other worker, 1st compaction" none "$(sstart "$t/wt" c2 compact)"
sstart "$t/repo" c3 compact >/dev/null
expect "coordinator on main, 2nd compaction" none "$(sstart "$t/repo" c3 compact)"
sstart "$t/plain" c4 compact >/dev/null
expect "2nd compaction, non-repo cwd" none "$(sstart "$t/plain" c4 compact)"

echo "--- $fails failed"
exit "$fails"
