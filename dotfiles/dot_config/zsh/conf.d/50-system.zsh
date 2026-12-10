# SPDX-License-Identifier: GPL-3.0-or-later
# System helpers: journal, services, night light and the backup timer.
# Everything here is read-only unless the function name says otherwise.

# Failed units and priority-3 messages from this boot, newest last.
alias jerr='journalctl -p 3 -xb --no-pager'
# The whole boot log, without paging.
alias jboot='journalctl -b --no-pager'

# Follow one unit. `jfollow hyprland` is the fastest way to watch a session
# misbehave; Ctrl-C stops the follow, not the unit.
jfollow() {
  local unit=${1:?usage: jfollow <unit>}
  journalctl -u "$unit" -f --no-pager
}

# The last N lines of a unit from this boot (default 80).
junit() {
  local unit=${1:?usage: junit <unit> [lines]} lines=${2:-80}
  journalctl -u "$unit" -b --no-pager | tail -n "$lines"
}

# What listens right now, with the owning process named.
alias listening='ss -tulpn'

# hyprsunset: warm the screen without a polling daemon. `nightlight 4000` sets
# 4000 K, `nightlight off` returns to the identity (6500 K) profile.
nightlight() {
  local value=${1:-4000}
  if (( ! $+commands[hyprctl] )); then
    print -u2 -- 'nightlight: hyprctl is not available (Hyprland only)'
    return 127
  fi
  case $value in
    off | reset | identity) hyprctl hyprsunset identity ;;
    [0-9]##) hyprctl hyprsunset temperature "$value" ;;
    *)
      print -u2 -- 'usage: nightlight [off|<kelvin>]'
      return 2
      ;;
  esac
}

# State of the encrypted backup timer, one line each.
backup-status() {
  if (( ! $+commands[systemctl] )); then
    print -u2 -- 'backup-status: systemd is not running'
    return 1
  fi
  systemctl --user list-timers --all archway-restic.timer --no-pager 2> /dev/null
  systemctl --user is-active archway-restic.timer 2> /dev/null
}
