#!/usr/bin/env bash
# Sourced by the mac pane tools. Team tabs live in the coordinator's iTerm2 window, found by its
# ITERM_SESSION_ID (inherited by the coordinator's tool shells), so another project's window is never touched.

coord_uuid=${TEAM_COORD_SESSION:-${ITERM_SESSION_ID#*:}}

# Runs AppleScript inside `tell w` (the coordinator's window); `ct` is the coordinator's tab index.
osa() {
  osascript -e "tell application \"iTerm2\"
set w to missing value
set ct to 0
repeat with ww in windows
  set i to 0
  repeat with t in tabs of ww
    set i to i + 1
    repeat with s in sessions of t
      if unique id of s is \"$coord_uuid\" then
        set w to ww
        set ct to i
      end if
    end repeat
  end repeat
end repeat
if w is missing value then error \"coordinator iTerm session not found (run from the coordinator, or set TEAM_COORD_SESSION)\"
tell w
$1
end tell
end tell"
}

# A pane is idle when its tty runs nothing but a login shell.
idle_tty() { [[ -z $(ps -t "$(basename "$1")" -o comm= | grep -v -E '(login|-?zsh|-?bash)$' || true) ]]; }

# Prints "<pid> <session name>" for the claude process on a tty, if any.
claude_on_tty() {
  ps -t "$(basename "$1")" -o pid=,command= | awk '$2 ~ /(^|\/)claude$/ {
    name = "-"; for (i = 3; i <= NF; i++) if ($i == "--name") name = $(i + 1)
    print $1, name; exit }'
}
