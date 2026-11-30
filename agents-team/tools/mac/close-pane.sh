#!/usr/bin/env bash
# Usage: close-pane.sh <claude-pid | T<tab>.<pane>> [...]
# Sends /exit to that team session, waits for it to end, then closes its iTerm pane (found by tty, never by index).
# Refuses the coordinator's own tab.
set -euo pipefail
(( $# )) || { echo "usage: close-pane.sh <claude-pid|T<tab>.<pane>> [...]" >&2; exit 2; }
source "$(dirname "$0")/lib-mac.sh"
ct=$(osa 'return ct')

on_tty() { # $1 tty, $2 AppleScript run against the matching session s
  osa "repeat with t in tabs
repeat with s in sessions of t
if tty of s is \"$1\" then
$2
return \"ok\"
end if
end repeat
end repeat
return \"none\""
}

for key in "$@"; do
  if [[ $key == T*.* ]]; then
    t=${key#T}; t=${t%%.*}; p=${key#*.}
    (( t == ct )) && { echo "$key: the coordinator's tab; skipped"; continue; }
    tty=$(osa "return tty of session $p of tab $t")
    read -r pid _ <<<"$(claude_on_tty "$tty")" || true
    [[ -n ${pid:-} ]] || { echo "$key: no claude session on $tty"; continue; }
  else
    pid=$key
    t=$(ps -p "$pid" -o tty= 2>/dev/null | tr -d ' ' || true)
    [[ -n $t && $t != "??" ]] || { echo "$pid: not running or no tty"; continue; }
    tty=/dev/$t
    [[ $(on_tty "$tty" 'if (index of t) is ct then return "own"') != own ]] || { echo "$pid: in the coordinator's tab; skipped"; continue; }
  fi
  [[ $(on_tty "$tty" 'tell s to write text "/exit"') == ok ]] || { echo "$pid: no pane on $tty in the coordinator's window"; continue; }
  for _ in $(seq 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  if kill -0 "$pid" 2>/dev/null; then echo "$pid: still running after /exit; pane left open"; continue; fi
  if idle_tty "$tty"; then
    [[ $(on_tty "$tty" 'close s') == ok ]] && echo "$pid: exited, pane $tty closed" || echo "$pid: exited, pane already gone"
  else
    echo "$pid: exited, but $tty runs something else; pane left open"
  fi
done
