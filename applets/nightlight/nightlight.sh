#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# nightlight — hyprsunset on/off with one chord.
#
# Hyprland exposes hyprsunset through `hyprctl hyprsunset`. The state lives in
# ~/.local/state/archway/nightlight so the toggle knows what it did last even
# after a shell restart; hyprsunset itself keeps no state.
set -Eeuo pipefail

DRY_RUN=0
JSON=0
ACTION=toggle
KELVIN=${NIGHTLIGHT_KELVIN:-4000}

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/archway"
STATE_FILE="$STATE_DIR/nightlight.state"

usage() {
  cat << 'EOF'
nightlight — warm the screen (hyprsunset), Hyprland only

Usage:
  nightlight.sh [on|off|toggle|status] [--kelvin N] [--json] [--dry-run]

  on       set the temperature (default 4000 K)
  off      return to the identity profile
  toggle   flip between on and off
  status   print the current state

Environment: NIGHTLIGHT_KELVIN overrides the default temperature.
EOF
}

die() {
  printf 'nightlight: %s\n' "$1" >&2
  exit "${2:-1}"
}

notify() {
  command -v notify-send > /dev/null 2>&1 && notify-send -a Archway "Night light" "$1" > /dev/null 2>&1 || true
}

current() {
  if [[ -r $STATE_FILE ]]; then
    sed -n 's/^state=//p' "$STATE_FILE" | head -n1
  fi
}

write_state() {
  local value=$1
  ((DRY_RUN)) && return 0
  mkdir -p -- "$STATE_DIR"
  printf 'state=%s\nkelvin=%s\n' "$value" "$KELVIN" > "$STATE_FILE"
}

apply_on() {
  ((DRY_RUN)) && {
    printf '[dry-run] hyprctl hyprsunset temperature %s\n' "$KELVIN"
    return 0
  }
  hyprctl hyprsunset temperature "$KELVIN" > /dev/null || die "hyprctl hyprsunset failed (is hyprsunset running?)" 1
  write_state on
  if ((JSON)); then
    printf '{"state":"on","kelvin":%s}\n' "$KELVIN"
  else
    notify "on — ${KELVIN} K"
  fi
}

apply_off() {
  ((DRY_RUN)) && {
    printf '[dry-run] hyprctl hyprsunset identity\n'
    return 0
  }
  hyprctl hyprsunset identity > /dev/null || die "hyprctl hyprsunset failed (is hyprsunset running?)" 1
  write_state off
  if ((JSON)); then
    printf '{"state":"off"}\n'
  else
    notify 'off'
  fi
}

status() {
  local state
  state=$(current)
  [[ -n $state ]] || state=unknown
  if ((JSON)); then
    printf '{"state":"%s","kelvin":%s}\n' "$state" "$KELVIN"
  else
    printf 'nightlight: %s\n' "$state"
  fi
}

while (($#)); do
  case $1 in
    --help | -h)
      usage
      exit 0
      ;;
    --dry-run) DRY_RUN=1 ;;
    --json) JSON=1 ;;
    --kelvin)
      shift
      KELVIN=${1:-}
      ;;
    --kelvin=*) KELVIN=${1#*=} ;;
    on | off | toggle | status) ACTION=$1 ;;
    *) die "unexpected argument: $1 (try --help)" 2 ;;
  esac
  shift
done

[[ $KELVIN =~ ^[0-9]+$ ]] || die "--kelvin needs a number" 2
((KELVIN >= 1000 && KELVIN <= 10000)) || die "--kelvin must be between 1000 and 10000" 2

command -v hyprctl > /dev/null 2>&1 || die "hyprctl not found (Hyprland only)" 3

case $ACTION in
  status) status ;;
  on) apply_on ;;
  off) apply_off ;;
  toggle)
    if [[ $(current) == on ]]; then
      apply_off
    else
      apply_on
    fi
    ;;
esac
