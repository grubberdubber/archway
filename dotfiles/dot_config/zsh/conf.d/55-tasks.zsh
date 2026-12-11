# SPDX-License-Identifier: GPL-3.0-or-later
# Taskwarrior — short commands for the three things a list is for: capture,
# see what is next, and close it. Anything longer stays `task`.
#
# TASKRC/TASKDATA are exported in 00-env.zsh, so these helpers work from any
# directory without a project-local config.

if (( $+commands[task] )); then
  alias t=task
  alias tn='task next'
  alias tl='task list'

  # Capture in one line. The description is quoted as a whole: `ta fix the
  # parser` must be one task, not five words task tries to parse as modifiers.
  ta() {
    if (( ! $# )); then
      print -u2 -- 'usage: ta <description> [project:<name>] [+tag] [due:<date>]'
      return 2
    fi
    task add "$@"
  }

  # Complete by id only; a typo must not close the wrong task or, worse, match
  # an expression like `+work`.
  td() {
    local id=${1:-}
    if [[ ! $id =~ ^[0-9]+$ ]]; then
      print -u2 -- "usage: td <id>  (not '${id:-<empty>}')"
      return 2
    fi
    task "$id" done
  }

  # The TUI when it is installed, the plain next list otherwise. The applet owns
  # the environment so the keybind and this helper cannot drift apart.
  taskui() {
    if (( $+commands[archway] )); then
      archway applet tasks
    elif (( $+commands[taskwarrior-tui] )); then
      taskwarrior-tui
    else
      task next
    fi
  }

  # One line for a status prompt or a screenshot.
  tcount() {
    task rc.verbose=nothing rc.color=off +PENDING count 2> /dev/null |
      awk 'END { printf "pending %d\n", $1 + 0 }'
  }
fi
