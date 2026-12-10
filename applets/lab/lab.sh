#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# lab — one disposable distrobox per engagement, never on the host.
#
# Containers are prefixed `lab-` and always created from an image the user
# names. Archway does not install offensive tooling on the host, does not run
# `sudo` inside the container and never removes a container without an explicit
# --yes on a name it created.
set -Eeuo pipefail

DRY_RUN=0
JSON=0
ROFI=0
ASSUME_YES=0
MODE=list
NAME=''
IMAGE=''
PREFIX='lab-'

usage() {
  cat << 'EOF'
lab — disposable lab containers (distrobox)

Usage:
  lab.sh                          list lab-* containers
  lab.sh create <name> --image REF
  lab.sh enter <name>
  lab.sh rm <name> [--yes]
  lab.sh --rofi                   pick a container and enter it
  lab.sh --json list

Options:
  --image REF    container image, required for create. Kali's official image is
                 docker.io/kalilinux/kali-rolling; any registry reference works.
  --yes          skip the confirmation for rm (never implied by --dry-run)
  --dry-run      print the distrobox command; change nothing

Names are validated ([a-z0-9-], max 24 chars) and prefixed with lab- so this
command can never touch a container Archway did not create.
EOF
}

die() {
  printf 'lab: %s\n' "$1" >&2
  exit "${2:-1}"
}

check_name() {
  local raw=$1
  [[ $raw =~ ^[a-z0-9][a-z0-9-]{0,23}$ ]] ||
    die "invalid name '$raw' (lowercase letters, digits and dashes, max 24)" 2
  printf '%s%s' "$PREFIX" "$raw"
}

require_distrobox() {
  command -v distrobox > /dev/null 2>&1 || die 'distrobox is not installed (/usr/share/archway in the security-lab profile)' 3
}

labs() {
  distrobox list 2> /dev/null | awk -F'|' 'NR > 1 {
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
    if ($2 ~ /^lab-/) print $2
  }'
}

list_plain() {
  local name found=0
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    found=1
    printf '%s\n' "$name"
  done < <(labs)
  ((found)) || printf 'no lab containers yet. create one:\n  lab create <name> --image docker.io/kalilinux/kali-rolling\n' >&2
}

list_json() {
  local sep='' name
  printf '{"labs":['
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    printf '%s"%s"' "$sep" "$name"
    sep=','
  done < <(labs)
  printf ']}\n'
}

create() {
  local full
  [[ -n $IMAGE ]] || die 'create needs --image REF' 2
  full=$(check_name "$NAME")
  if labs | grep -qxF -- "$full"; then
    die "container already exists: $full" 1
  fi
  if ((DRY_RUN)); then
    printf '[dry-run] distrobox create --name %q --image %q --yes\n' "$full" "$IMAGE"
    return 0
  fi
  distrobox create --name "$full" --image "$IMAGE" --yes ||
    die "distrobox create failed for $full" 1
  printf 'lab: %s created. Enter it with: lab enter %s\n' "$full" "${full#"$PREFIX"}"
  printf 'lab: tools installed inside stay inside; remove the container to discard them.\n'
}

enter() {
  local full
  full=$(check_name "$NAME")
  labs | grep -qxF -- "$full" || die "no such container: $full" 4
  if ((DRY_RUN)); then
    printf '[dry-run] distrobox enter %q\n' "$full"
    return 0
  fi
  exec distrobox enter "$full"
}

remove() {
  local full
  full=$(check_name "$NAME")
  labs | grep -qxF -- "$full" || die "no such container: $full" 4
  if ((! ASSUME_YES)); then
    printf 'This deletes %s and everything installed inside it.\n' "$full" >&2
    local answer
    read -r -p "Type the container name to confirm: " answer
    [[ $answer == "$full" ]] || die 'cancelled' 4
  fi
  if ((DRY_RUN)); then
    printf '[dry-run] distrobox rm --force %q\n' "$full"
    return 0
  fi
  distrobox rm --force "$full" || die "distrobox rm failed for $full" 1
  printf 'lab: %s removed\n' "$full"
}

rofi_pick() {
  command -v rofi > /dev/null 2>&1 || die 'rofi is not installed' 3
  local choice
  choice=$(list_plain | rofi -dmenu -i -p 'Lab' -no-custom) || exit 0
  [[ -n $choice && $choice != no\ lab* ]] || exit 0
  NAME=${choice#"$PREFIX"}
  enter
}

while (($#)); do
  case $1 in
    --help | -h)
      usage
      exit 0
      ;;
    --dry-run) DRY_RUN=1 ;;
    --json) JSON=1 ;;
    --rofi) ROFI=1 ;;
    --yes) ASSUME_YES=1 ;;
    --image)
      shift
      IMAGE=${1:-}
      ;;
    --image=*) IMAGE=${1#*=} ;;
    create | enter | rm | list)
      MODE=$1
      ;;
    *)
      if [[ -z $NAME ]]; then
        NAME=$1
      else
        die "unexpected argument: $1 (try --help)" 2
      fi
      ;;
  esac
  shift
done

require_distrobox

case $MODE in
  list)
    if ((ROFI)); then
      rofi_pick
    elif ((JSON)); then
      list_json
    else
      list_plain
    fi
    ;;
  create) create ;;
  enter) enter ;;
  rm) remove ;;
esac
