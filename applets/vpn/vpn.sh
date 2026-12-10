#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# vpn — connect a WireGuard/OpenVPN NetworkManager profile without stealing the
# default route.
#
# A lab VPN must only carry the lab's subnets. If it becomes the default route,
# a `cargo build` or a browser tab silently goes through the lab, which is both
# slow and a scope violation. This applet therefore pins
# `ipv4.never-default yes` / `ipv6.never-default yes` on the profile before
# connecting; `--allow-default-route` keeps NetworkManager's own behaviour.
#
# Profiles are still created by the user (`nmcli connection import`, the desktop
# UI, or the provider's file). Archway does not invent tunnels or credentials.
set -Eeuo pipefail

DRY_RUN=0
JSON=0
ROFI=0
MODE=list
NAME=''
ALLOW_DEFAULT=0

usage() {
  cat << 'EOF'
vpn — lab VPN profiles, no default route

Usage:
  vpn.sh                      list VPN profiles (active state included)
  vpn.sh up <name>            pin never-default, connect
  vpn.sh down <name>          disconnect
  vpn.sh status               active VPN connections
  vpn.sh --rofi               pick a profile; pick an active one to disconnect
  vpn.sh --json list          machine-readable output

Options:
  --allow-default-route       do not pin never-default (uses NM's own setting)
  --dry-run                   print the nmcli commands; change nothing

Requires: NetworkManager (nmcli). WireGuard and OpenVPN profiles must already
exist. Nothing here stores or reads a private key.
EOF
}

die() {
  printf 'vpn: %s\n' "$1" >&2
  exit "${2:-1}"
}

have_nmcli() {
  command -v nmcli > /dev/null 2>&1 || die 'nmcli not found (install networkmanager)' 3
}

# nmcli terse output escapes a literal ':' inside a name as '\:'; split on the
# last field instead of the first so names survive.
profiles() {
  nmcli --terse --fields NAME,TYPE connection show 2> /dev/null |
    while IFS= read -r line; do
      case $line in
        *:vpn | *:wireguard) printf '%s\n' "${line%:*}" ;;
      esac
    done
}

active() {
  nmcli --terse --fields NAME,TYPE connection show --active 2> /dev/null |
    while IFS= read -r line; do
      case $line in
        *:vpn | *:wireguard) printf '%s\n' "${line%:*}" ;;
      esac
    done
}

is_active() {
  local name=$1
  active | grep -qxF -- "$name"
}

list_plain() {
  local name
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    if is_active "$name"; then
      printf '* %s\n' "$name"
    else
      printf '  %s\n' "$name"
    fi
  done < <(profiles)
}

list_json() {
  local sep='' name
  printf '{"vpn":['
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    printf '%s{"name":"%s","active":%s}' "$sep" "$name" \
      "$(is_active "$name" && echo true || echo false)"
    sep=','
  done < <(profiles)
  printf ']}\n'
}

pin_no_default() {
  local name=$1
  ((ALLOW_DEFAULT)) && return 0
  if ((DRY_RUN)); then
    printf '[dry-run] nmcli connection modify %q ipv4.never-default yes ipv6.never-default yes\n' "$name"
    return 0
  fi
  nmcli connection modify "$name" ipv4.never-default yes ipv6.never-default yes ||
    die "could not pin never-default on '$name'" 1
}

up() {
  local name=$1
  [[ -n $name ]] || die 'usage: vpn.sh up <name>' 2
  profiles | grep -qxF -- "$name" || die "no such VPN profile: $name" 4
  pin_no_default "$name"
  if ((DRY_RUN)); then
    printf '[dry-run] nmcli connection up %q\n' "$name"
    return 0
  fi
  nmcli connection up "$name" > /dev/null || die "could not bring '$name' up" 1
  printf 'vpn: %s up (no default route)\n' "$name"
}

down() {
  local name=$1
  [[ -n $name ]] || die 'usage: vpn.sh down <name>' 2
  if ((DRY_RUN)); then
    printf '[dry-run] nmcli connection down %q\n' "$name"
    return 0
  fi
  nmcli connection down "$name" > /dev/null || die "could not bring '$name' down" 1
  printf 'vpn: %s down\n' "$name"
}

rofi_pick() {
  command -v rofi > /dev/null 2>&1 || die 'rofi is not installed' 3
  local choice name
  choice=$(list_plain | rofi -dmenu -i -p 'VPN' -no-custom) || exit 0
  name=${choice#[* ]}
  name=${name# }
  [[ -n $name ]] || exit 0
  if is_active "$name"; then
    down "$name"
  else
    up "$name"
    command -v notify-send > /dev/null 2>&1 &&
      notify-send -a Archway 'VPN' "$name connected (no default route)" || true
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
    --rofi) ROFI=1 ;;
    --allow-default-route) ALLOW_DEFAULT=1 ;;
    up | down | list | status)
      MODE=$1
      ;;
    *)
      if [[ $MODE == up || $MODE == down ]]; then
        NAME=${NAME:+$NAME }$1
      else
        die "unexpected argument: $1 (try --help)" 2
      fi
      ;;
  esac
  shift
done

have_nmcli

case $MODE in
  up) up "$NAME" ;;
  down) down "$NAME" ;;
  status)
    if ((JSON)); then
      list_json
    else
      active | sed 's/^/active: /'
    fi
    ;;
  list)
    if ((ROFI)); then
      rofi_pick
    elif ((JSON)); then
      list_json
    else
      list_plain
    fi
    ;;
esac
