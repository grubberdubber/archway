#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# scratchpad — Hyprland special workspaces that appear and disappear.
#
# A window on `special:<name>` is invisible until `togglespecialworkspace` shows
# it, so a terminal or the notes editor costs no workspace and no tiling slot.
# The first press launches the app if no client with that class exists yet; the
# window rule in hyprland.lua places it on the special workspace automatically.
set -Eeuo pipefail

DRY_RUN=0
KIND=term

usage() {
  cat << 'EOF'
scratchpad — toggle a Hyprland special workspace

Usage:
  scratchpad.sh [term|notes]

  term    kitty on special:term       (class scratch-term)
  notes   today's note on special:notes (class scratch-notes)

Press again to hide it. Windows stay alive between toggles, so a shell keeps its
history and the note keeps unsaved buffers.
EOF
}

die() {
  printf 'scratchpad: %s\n' "$1" >&2
  exit "${2:-1}"
}

while (($#)); do
  case $1 in
    --help | -h)
      usage
      exit 0
      ;;
    --dry-run) DRY_RUN=1 ;;
    term | notes) KIND=$1 ;;
    *) die "unexpected argument: $1 (try --help)" 2 ;;
  esac
  shift
done

command -v hyprctl > /dev/null 2>&1 || die 'hyprctl not found (Hyprland only)' 3

case $KIND in
  term)
    CLASS=scratch-term
    WORKSPACE=term
    CMD=(kitty --class scratch-term)
    ;;
  notes)
    CLASS=scratch-notes
    WORKSPACE=notes
    ARCHWAY=$(command -v archway || printf '%s/.local/bin/archway' "$HOME")
    CMD=("$ARCHWAY" applet notes open)
    # The editor needs a terminal; kitty provides one and carries the class.
    CMD=(kitty --class scratch-notes -e "${CMD[@]}")
    ;;
esac

window_exists() {
  hyprctl clients -j 2> /dev/null |
    jq -e --arg c "$CLASS" 'any(.[]; .class == $c)' > /dev/null 2>&1
}

toggle() {
  hyprctl dispatch togglespecialworkspace "$WORKSPACE" > /dev/null ||
    die "could not toggle special:$WORKSPACE" 1
}

if window_exists; then
  ((DRY_RUN)) && {
    printf '[dry-run] hyprctl dispatch togglespecialworkspace %s\n' "$WORKSPACE"
    exit 0
  }
  toggle
  exit 0
fi

((DRY_RUN)) && {
  printf '[dry-run] spawn: %s\n' "${CMD[*]}"
  printf '[dry-run] hyprctl dispatch togglespecialworkspace %s\n' "$WORKSPACE"
  exit 0
}

setsid "${CMD[@]}" > /dev/null 2>&1 &

# Wait for the rule to place the new window, then show it. A fixed sleep loses
# the race on a loaded machine; polling the client list is deterministic.
for _ in {1..30}; do
  if window_exists; then
    toggle
    exit 0
  fi
  sleep 0.1
done

die "the window never appeared (check hyprland.lua rules for $CLASS)" 1
