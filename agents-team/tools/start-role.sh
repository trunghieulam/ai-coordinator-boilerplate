#!/usr/bin/env bash
# Usage: start-role.sh [--dir] <role>   (--dir only prints the folder)
#        start-role.sh task <folder> <prompt-file>   (a one-off session with its own brief)
# Starts one team member's Claude Code session in its own folder with its starting prompt.
# A role is any agents-team/prompts/<role>.md and runs in .claude/worktrees/<role>; "coordinator" and
# "sub-coordinator" run in the main checkout.
# Settings (agents-team/team.env, or the environment): TEAM_PREFIX (session names <prefix>-<role>, default team), TEAM_PROJECT (name in the preamble, default the
#   repo folder), TEAM_HOST (sub-coordinator name <prefix>-<host>-coordinator, default mac|windows|linux),
#   TEAM_TEST_CMD (the suite named in the preamble), TEAM_CHROME_ROLES (roles started with --chrome, default designer).
# Overrides: TEAM_ROLE_MODEL, TEAM_ROLE_FLAGS, TEAM_ROLE_COMPACT, TEAM_PERMISSION_MODE (default auto), TEAM_CACHE_TTL
#   (e.g. 5m), TEAM_ROLE_EFFORT (claude --effort); the effort and cache TTL never reach the coordinator.
set -euo pipefail

root="$(dirname "$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir)")"
dir_only=0; [[ ${1:-} == --dir ]] && { dir_only=1; shift; }
role=${1:?role}
# Project settings; a variable already set in the environment wins.
# shellcheck disable=SC1091
[[ -f $root/agents-team/team.env ]] && source "$root/agents-team/team.env"
prompts="$root/agents-team/prompts"
flags="${TEAM_ROLE_FLAGS:-}"

body() { awk 'f{print} /^---$/{f=1}' "$1"; }

prefix=${TEAM_PREFIX:-team}
project=${TEAM_PROJECT:-$(basename "$root")}
case $(uname -s) in Darwin) host=mac ;; MINGW*|MSYS*|CYGWIN*) host=windows ;; *) host=linux ;; esac
host=${TEAM_HOST:-$host}

case $role in
  coordinator) dir="$root"; prompt=$(body "$prompts/coordinator.md") ;;
  sub-coordinator) dir="$root"; prompt=$(body "$prompts/sub-coordinator.md") ;;
  task)      dir=${2:?folder}; [[ $dir == /* ]] || dir="$root/$dir"; f=${3:?prompt file}; [[ $f == /* ]] || f="$root/$f"; prompt=$(cat "$f")
             grep -qi 'chrome' "$f" && flags="$flags --chrome"
             # No claude.ai connectors or MCP servers (~3k tokens a call) unless the brief names Chrome or MCP.
             grep -qiE 'chrome|mcp' "$f" || { flags="$flags --strict-mcp-config"; export ENABLE_CLAUDEAI_MCP_SERVERS=false; } ;;
  *) [[ $role =~ ^[a-z0-9][a-z0-9-]*$ && -f $prompts/$role.md ]] || { echo "unknown role: $role (no agents-team/prompts/$role.md)" >&2; exit 2; }
     dir="$root/.claude/worktrees/$role"; prompt=$(body "$prompts/$role.md")
     [[ " ${TEAM_CHROME_ROLES-designer} " == *" $role "* ]] && flags="$flags --chrome" ;;
esac

task_line="Your task: your role's block under \"Current resume points\" in docs/HANDOFF.md, or the coordinator's brief it points to. Read only that and the files and skills the task names."
exit_line="One ticket per session: after its GO, write your resume point and exit."
[[ $role == task ]] && exit_line="One ticket per session: after its GO, exit; write nothing to HANDOFF (the GO and the coordinator record it). Only on pause or block, add a 3-line resume point to your role's block (grep -n '^### ' docs/HANDOFF.md, then Read only that range)."
[[ $role == task ]] && task_line="Your task is the brief below; do not read docs/HANDOFF.md. Read only the files, sections and skills the brief names."
tests=${TEAM_TEST_CMD:-the test command in AGENTS.md}
preamble="$project team session ($role). Rules: AGENTS.md and agents-team/AGENTS.md (communication, tickets, ownership, locks, token budget, pausing). The coordinator is the session named in \$(git rev-parse --git-common-dir)/claude-locks/coordinator.lock; message it with SendMessage (load SendMessage and ListAgents with ToolSearch first), two messages per ticket at most (the GO, or a blocker or question; no acks). $exit_line Batch your reads into one response or one chained command; after 3 reads of one file, stop and list the functions you need, then read those ranges at once. $task_line Read docs by section (grep -n '^#' file, then sed -n the range), never a whole spec. Tests: while iterating run only yours (with a filter), the full suite ($tests) once after your last origin/main merge, before the GO (don't re-merge to chase main); run them in the foreground (Bash timeout up to 600000), background only jobs over ~8 min. Work the brief did not ask for (a new gate, a perf hunt, a second feature) goes to the coordinator as your blocker message with a recommendation, not into this ticket. When the coordinator says \"pause\", follow .claude/skills/pausing-the-team/SKILL.md (worker steps). Exit when your queue is empty or blocked, after your resume point and one line to the coordinator."
[[ $role == coordinator || $role == sub-coordinator ]] || prompt="$preamble

$prompt"

[[ -n ${TEAM_CACHE_TTL:-} && $role != *coordinator ]] && export CLAUDE_CODE_PROMPT_CACHE_TTL=$TEAM_CACHE_TTL
effort=""; [[ $role == *coordinator ]] || effort=${TEAM_ROLE_EFFORT:-}
[[ -z $effort || $effort =~ ^(low|medium|high|xhigh|max)$ ]] || { echo "bad TEAM_ROLE_EFFORT: $effort (low|medium|high|xhigh|max)" >&2; exit 2; }
[[ -d $dir ]] || { echo "missing folder for $role: $dir (create the worktree first, see agents-team/README.md)" >&2; exit 3; }
(( dir_only )) && { echo "$dir"; exit 0; }
cd "$dir"
printf '\033]0;%s\007' "$role"
model=${TEAM_ROLE_MODEL:-}
case $role in
  coordinator|sub-coordinator) compact=400k ;;
  designer) compact=250k ;;   # screenshots and images fill a designer's context fast
  *) compact=300k ;;          # standing roles and task sessions: the GO lands before the first compaction
esac
name="$prefix-$role"
[[ $role == sub-coordinator ]] && name="$prefix-$host-coordinator"
[[ $role == task ]] && name="$prefix-task-$(basename "${3%.*}")"
# The session's children (sessions it starts) must not inherit its --name, model and effort.
compact="${TEAM_ROLE_COMPACT:-$compact}"
unset TEAM_ROLE_FLAGS TEAM_ROLE_MODEL TEAM_ROLE_COMPACT TEAM_ROLE_EFFORT
# shellcheck disable=SC2086
exec claude ${model:+--model "$model"} ${effort:+--effort "$effort"} --name "$name" --permission-mode "${TEAM_PERMISSION_MODE:-auto}" $flags --autocompact "$compact" "$prompt"
