#!/usr/bin/env bash
# Offline test for affected-tests.sh: one throwaway repo, one commit per case.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
r="$t/repo"; git init -q -b main "$r"
mkdir -p "$r/agents-team/tools" "$r/src/core" "$r/tests" "$r/docs"
cp "$here/affected-tests.sh" "$r/agents-team/tools/"
cat > "$r/agents-team/team.env" <<'EOF'
: "${TEAM_FULL_SUITE_PATHS:=src/core/* pyproject.toml}"
: "${TEAM_GUARD_TESTS:=tests/test_guard.py}"
EOF
echo 'def parse(): pass' > "$r/src/parser.py"
echo 'def lonely(): pass' > "$r/src/lonely.py"
echo 'x = 1' > "$r/src/core/engine.py"
echo 'from src.parser import parse' > "$r/tests/test_parser.py"
echo 'import os' > "$r/tests/test_guard.py"
echo '# notes' > "$r/docs/a.md"
g() { git -C "$r" -c core.autocrlf=false -c user.name=t -c user.email=nobody "$@"; }
g add -A; g commit -q -m base
fails=0
at() { (cd "$r" && bash agents-team/tools/affected-tests.sh HEAD~1 HEAD); }
case_() {  # case_ <label> <want tier> <want FILES or -> <file to change>...
  local label="$1" tier="$2" files="$3"; shift 3
  for f in "$@"; do echo "# $label" >> "$r/$f"; done
  g add -A; g commit -q -m "$label"
  out="$(at)"
  got_t="$(printf '%s\n' "$out" | sed -nE 's/^TIER ([0-9]).*/\1/p')"
  got_f="$(printf '%s\n' "$out" | sed -n 's/^FILES=//p')"; [ -n "$got_f" ] || got_f=-
  if [ "$got_t" = "$tier" ] && [ "$got_f" = "$files" ]; then echo "PASS  $label -> tier $got_t, FILES $got_f"
  else echo "FAIL  $label -> got tier $got_t FILES '$got_f', want tier $tier FILES '$files'"; echo "      $out"; fails=$((fails + 1)); fi
}
case_ "docs only" 0 - docs/a.md
case_ "test only" 1 "tests/test_guard.py tests/test_parser.py" tests/test_parser.py
case_ "code with a test" 2 "tests/test_guard.py tests/test_parser.py" src/parser.py
case_ "code no test names" 3 - src/lonely.py
case_ "core path" 3 - src/core/engine.py src/parser.py
[ "$fails" = 0 ] && echo "affected-tests tests passed" || echo "affected-tests: $fails failed"
exit "$fails"
