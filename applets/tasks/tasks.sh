#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# tasks — the Taskwarrior entry point used by the bar and the keybind.
#
# The applet owns the environment (TASKRC/TASKDATA) so the CLI, the bar module
# and the keybind always read the same database. It never syncs, never edits
# tasks in bulk and refuses an id that is not numeric.
set -Eeuo pipefail

JSON=0
DRY_RUN=0
MODE=open
ARG=''

CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}
DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
export TASKRC=${TASKRC:-$CONFIG_HOME/taskwarrior/taskrc}
export TASKDATA=${TASKDATA:-$DATA_HOME/task}

usage() {
  cat << 'EOF'
tasks — Taskwarrior with the Archway paths

Usage:
  tasks.sh                     open the task list (taskwarrior-tui if present)
  tasks.sh next                print the next tasks
  tasks.sh list                print every pending task
  tasks.sh add <description>   capture a task
  tasks.sh done <id>           complete one task
  tasks.sh count               print pending / due / overdue counts
  tasks.sh --json count        the same counts as JSON
  tasks.sh --help

The database is $XDG_DATA_HOME/task and the config is
~/.config/taskwarrior/taskrc. Set TASKRC or TASKDATA to override either.
EOF
}

die() {
  printf 'tasks: %s\n' "$1" >&2
  exit "${2:-1}"
}

have() { command -v "$1" > /dev/null 2>&1; }

require_task() {
  have task || die 'taskwarrior is not installed (pacman -S task)' 127
}

# `task ... count` prints the number with rc.verbose:nothing. Anything else on
# stdout (a warning, a colour escape) is discarded instead of becoming "NaN".
count_filter() {
  require_task
  task rc.verbose=nothing rc.confirmation=off rc.color=off "$@" count 2> /dev/null |
    awk 'END { print $1 + 0 }'
}

status_counts() {
  local pending due overdue
  pending=$(count_filter +PENDING)
  due=$(count_filter +PENDING due.before:tomorrow)
  overdue=$(count_filter +PENDING due.before:now)
  if ((JSON)); then
    printf '{"pending":%d,"due":%d,"overdue":%d}\n' "$pending" "$due" "$overdue"
  else
    printf 'pending %d  due %d  overdue %d\n' "$pending" "$due" "$overdue"
  fi
}

cmd_open() {
  require_task
  if have taskwarrior-tui; then
    exec taskwarrior-tui
  fi
  task next || true
  printf '\nPress Enter to close\n'
  read -r _ < /dev/tty || true
}

cmd_add() {
  require_task
  [[ -n $ARG ]] || die 'usage: tasks.sh add <description>' 2
  if ((DRY_RUN)); then
    printf '[dry-run] task add %s\n' "$ARG"
    return 0
  fi
  task add "$ARG"
}

cmd_done() {
  require_task
  [[ $ARG =~ ^[0-9]+$ ]] || die "not a task id: ${ARG:-<empty>}" 2
  if ((DRY_RUN)); then
    printf '[dry-run] task %s done\n' "$ARG"
    return 0
  fi
  task "$ARG" "done"
}

main() {
  while (($#)); do
    case $1 in
      --json) JSON=1 ;;
      --dry-run) DRY_RUN=1 ;;
      -h | --help | help)
        usage
        return 0
        ;;
      open | next | list | add | done | count)
        MODE=$1
        shift
        ARG=$*
        break
        ;;
      *)
        die "unknown argument: $1 (try --help)" 2
        ;;
    esac
    shift
  done

  require_task
  case $MODE in
    open) cmd_open ;;
    next) task next ;;
    list) task list ;;
    add) cmd_add ;;
    done) cmd_done ;;
    count) status_counts ;;
  esac
}

main "$@"
