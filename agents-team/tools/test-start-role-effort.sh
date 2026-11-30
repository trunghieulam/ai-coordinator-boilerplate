#!/usr/bin/env bash
# Dry run of start-role.sh's TEAM_ROLE_EFFORT and session names with a fake claude on PATH; nothing starts.
cd "$(dirname "$0")" || exit 1
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf '#!/bin/bash\necho "${@:1:$#-1}"\n' > "$d/claude"; chmod +x "$d/claude"
mkdir "$d/w"; echo "brief" > "$d/b.md"
run() { env PATH="$d:$PATH" "$@" 2>&1 | tail -1 | tr -d '\033' | sed 's/^\]0;[a-z-]*\x07//'; }
task=$(run env TEAM_ROLE_EFFORT=medium ./start-role.sh task "$d/w" "$d/b.md")
plain=$(run env -u TEAM_ROLE_EFFORT ./start-role.sh task "$d/w" "$d/b.md")
coord=$(run env TEAM_ROLE_EFFORT=medium ./start-role.sh coordinator)
bad=$(run env TEAM_ROLE_EFFORT=fast ./start-role.sh task "$d/w" "$d/b.md")
sub=$(run env TEAM_PREFIX=acme TEAM_HOST=mac TEAM_ROLE_EFFORT=high ./start-role.sh sub-coordinator)
unknown=$(run ./start-role.sh no-such-role)
printf 'task medium: %s\ntask unset:  %s\ncoordinator: %s\nbad value:   %s\nsub-coord:   %s\nunknown:     %s\n' "$task" "$plain" "$coord" "$bad" "$sub" "$unknown"
fail=0
want() { grep -Eq -- "$2" <<<"$1" || { echo "FAIL want: $2 in: $1"; fail=1; }; }
want "$task" '--effort medium --name'
want "$bad" '^bad TEAM_ROLE_EFFORT: fast'
want "$coord" '^--name team-coordinator --permission-mode auto --autocompact 400k$'
want "$sub" '^--name acme-mac-coordinator --permission-mode auto --autocompact 400k$'
want "$unknown" '^unknown role: no-such-role'
grep -q -- '--effort' <<<"$plain$coord" && { echo "FAIL --effort without TEAM_ROLE_EFFORT or on the coordinator"; fail=1; }
grep -q 'TEAM_ROLE_EFFORT' mac/start-in-tab.sh || { echo "FAIL mac/start-in-tab.sh does not forward TEAM_ROLE_EFFORT"; fail=1; }
[ $fail = 0 ] && echo "start-role effort tests passed"; exit $fail
