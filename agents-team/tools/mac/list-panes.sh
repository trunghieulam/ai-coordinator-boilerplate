#!/usr/bin/env bash
# Usage: list-panes.sh   Prints each pane of the coordinator's iTerm window: key T<tab>.<pane>, tty, claude pid, session name.
set -euo pipefail
source "$(dirname "$0")/lib-mac.sh"
ct=$(osa 'return ct')
tabs=$(osa 'return (count of tabs)')
for (( t = 1; t <= tabs; t++ )); do
  panes=$(osa "return (count of sessions of tab $t)")
  for (( p = 1; p <= panes; p++ )); do
    tty=$(osa "return tty of session $p of tab $t")
    read -r pid name <<<"$(claude_on_tty "$tty")" || true
    note=""; (( t == ct )) && note=" (coordinator tab)"
    printf 'T%s.%s\t%s\tclaude=%s\t%s%s\n' "$t" "$p" "$tty" "${pid:-none}" "${name:-idle}" "$note"
  done
done
