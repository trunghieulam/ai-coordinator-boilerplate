#!/usr/bin/env bash
# Runs this host's version of the pane tool: mac/ (iTerm2) on macOS, win/ (Windows Terminal) otherwise.
d="$(cd "$(dirname "$0")" && pwd)"; [[ $(uname) == Darwin ]] && h=mac || h=win
exec bash "$d/$h/$(basename "$0")" "$@"
