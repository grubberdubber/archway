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

# Network diagnosis with a real interface. `netdiag host` opens trippy's TUI;
# `netdiag --report host` prints ten rounds, which is what goes in a ticket.
# mtr is the fallback, and ping is the last resort.
netdiag() {
  local report=0 host
  if [[ ${1:-} == --report ]]; then
    report=1
    shift
  fi
  host=${1:?usage: netdiag [--report] <host>}
  shift
  if (( report == 0 )) && [[ -t 1 ]] && (( $+commands[trippy] )); then
    exec trippy --dns-resolve-method system "$host"
  fi
  if (( $+commands[trippy] )); then
    trippy --mode report --report-cycles 10 --dns-resolve-method system "$host"
  elif (( $+commands[mtr] )); then
    mtr -rwzc 10 "$host"
  else
    ping -c 10 "$host"
  fi
}

# Per-process bandwidth. bandwhich needs privileges for packet capture; when it
# cannot read the interfaces it fails loudly instead of printing zeros, so the
# fallbacks are nethogs and iftop, then the kernel counters.
netwatch() {
  if (( $+commands[bandwhich] )); then
    exec bandwhich
  elif (( $+commands[nethogs] )); then
    print -u2 -- 'netwatch: nethogs needs root; run it yourself as: sudo nethogs'
    return 1
  elif (( $+commands[iftop] )); then
    print -u2 -- 'netwatch: iftop needs root; run it yourself as: sudo iftop'
    return 1
  else
    print -u2 -- 'netwatch: install bandwhich, nethogs or iftop'
    return 127
  fi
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
