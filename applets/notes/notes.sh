#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# notes — one daily note per day, inside the active engagement when there is
# one. `note "text"` (zsh) and the scratchpad both call this script, so the
# storage rule exists in exactly one place.
#
# Directory resolution, highest priority first:
#   $NOTES_DIR                       explicit override
#   $ENG_DIR/notes                   inside `eng <name> && eng use <name>`
#   ${XDG_DATA_HOME:-~/.local/share}/archway/notes
set -Eeuo pipefail

JSON=0
MODE=open

DRY_RUN=0
PRINT_PATH=0
TEXT=''

usage() {
  cat << 'EOF'
notes — daily notes that follow the engagement

Usage:
  notes.sh                        open today's note in $EDITOR (nvim)
  notes.sh open [--print-path]    same, or print the path without opening
  notes.sh add <text>             append a timestamped line
  notes.sh list                   list note files, newest first
  notes.sh path                   print today's note path
  notes.sh --json ...             machine-readable output

The directory is $NOTES_DIR, else $ENG_DIR/notes, else
~/.local/share/archway/notes. Notes are Markdown, one file per day.
EOF
}

die() {
  printf 'notes: %s\n' "$1" >&2
  exit "${2:-1}"
}

notes_dir() {
  if [[ -n ${NOTES_DIR:-} ]]; then
    printf '%s' "$NOTES_DIR"
  elif [[ -n ${ENG_DIR:-} ]]; then
    [[ -d $ENG_DIR ]] || die "ENG_DIR does not exist: $ENG_DIR" 3
    printf '%s/notes' "$ENG_DIR"
  else
    printf '%s/archway/notes' "${XDG_DATA_HOME:-$HOME/.local/share}"
  fi
}

today() { date +%F; }

ensure_note() {
  local dir file
  dir=$(notes_dir)
  file="$dir/$(today).md"
  [[ -d $dir ]] || {
    if ((DRY_RUN)); then
      printf '[dry-run] mkdir -p %s\n' "$dir"
      printf '%s' "$file"
      return 0
    fi
    mkdir -p -- "$dir" || die "cannot create $dir" 1
  }
  if [[ ! -f $file ]]; then
    ((DRY_RUN)) && {
      printf '[dry-run] create %s\n' "$file"
      printf '%s' "$file"
      return 0
    }
    {
      printf '# %s\n\n' "$(today)"
      printf '## Log\n\n'
    } > "$file" || die "cannot write $file" 1
  fi
  printf '%s' "$file"
}

cmd_open() {
  local file
  file=$(ensure_note)
  if ((PRINT_PATH || JSON)); then
    ((JSON)) && printf '{"note":"%s"}\n' "$file" || printf '%s\n' "$file"
    return 0
  fi
  ((DRY_RUN)) && {
    printf '[dry-run] %s %s\n' "${EDITOR:-nvim}" "$file"
    return 0
  }
  exec "${EDITOR:-nvim}" -- "$file"
}

cmd_add() {
  [[ -n $TEXT ]] || die "usage: notes.sh add <text>" 2
  local file dir
  file=$(ensure_note)
  dir=$(dirname -- "$file")
  if ((DRY_RUN)); then
    printf '[dry-run] append to %s: %s\n' "$file" "$TEXT"
    return 0
  fi
  chmod 700 -- "$dir" 2> /dev/null || true
  # A leading "- " keeps the line inside the `## Log` list.
  printf -- '- %s  %s\n' "$(date +%Y-%m-%dT%H:%M:%S)" "$TEXT" >> "$file" ||
    die "cannot append to $file" 1
  if ((JSON)); then
    printf '{"note":"%s","appended":true}\n' "$file"
  else
    printf '%s\n' "$file"
  fi
}

cmd_list() {
  local dir
  dir=$(notes_dir)
  if [[ ! -d $dir ]]; then
    ((JSON)) && printf '{"notes":[]}\n' || printf 'notes: no notes yet (%s)\n' "$dir"
    return 0
  fi
  local -a files=()
  local f
  while IFS= read -r f; do files+=("$f"); done < <(ls -1t "$dir"/*.md 2> /dev/null || true)
  if ((JSON)); then
    local sep=''
    printf '{"notes":['
    for f in "${files[@]}"; do
      printf '%s"%s"' "$sep" "$f"
      sep=','
    done
    printf ']}\n'
  else
    ((${#files[@]})) || {
      printf 'notes: no notes yet (%s)\n' "$dir"
      return 0
    }
    printf '%s\n' "${files[@]}"
  fi
}

while (($#)); do
  case $1 in
    --help | -h)
      usage
      exit 0
      ;;
    --json) JSON=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --print-path) PRINT_PATH=1 ;;
    add | open | list | path)
      MODE=$1
      ;;
    *)
      if [[ $MODE == add ]]; then
        TEXT=${TEXT:+$TEXT }$1
      else
        die "unexpected argument: $1 (try --help)" 2
      fi
      ;;
  esac
  shift
done

# `--print-path` only makes sense for open/path.
case $MODE in
  open) cmd_open ;;
  add) cmd_add ;;
  list) cmd_list ;;
  path) ensure_note ;;
  *) die "unknown mode: $MODE" 2 ;;
esac
