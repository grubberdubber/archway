#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# restic.sh — encrypted, incremental backups of the files that are painful to
# rebuild: Archway config, engagements and notes.
#
# Nothing here stores a password. The repository path and the *path* to the
# password file live in ~/.config/archway/restic.conf (0600); restic itself
# reads the secret through RESTIC_PASSWORD_FILE.
#
# A backup never runs without a repository, and a repository is never created
# without an explicit `init` (restic would otherwise need the password twice and
# could initialise the wrong directory).
# shellcheck shell=bash

if [[ -n ${ARCHWAY_RESTIC_LOADED:-} ]]; then return 0; fi
ARCHWAY_RESTIC_LOADED=1

readonly RESTIC_CONFIG="$CONFIG_DIR/restic.conf"
readonly RESTIC_DEFAULT_TAGS='archway'

restic_conf_get() {
  local key=$1
  [[ -r $RESTIC_CONFIG ]] || return 1
  sed -n "s/^${key}[[:space:]]*=[[:space:]]*//p" "$RESTIC_CONFIG" | head -n1
}

restic_conf_set() {
  local key=$1 value=$2 tmp
  ensure_dirs "$CONFIG_DIR"
  tmp=$(mktemp "$CONFIG_DIR/.restic.XXXXXX")
  chmod 600 "$tmp"
  if [[ -r $RESTIC_CONFIG ]]; then
    grep -v "^${key}[[:space:]]*=" "$RESTIC_CONFIG" > "$tmp" || true
  fi
  printf '%s=%s\n' "$key" "$value" >> "$tmp"
  mv -f -- "$tmp" "$RESTIC_CONFIG"
  chmod 600 "$RESTIC_CONFIG"
}

restic_load() {
  RESTIC_REPO=$(restic_conf_get repository || true)
  RESTIC_PASS=$(restic_conf_get password_file || true)
  RESTIC_PATHS=$(restic_conf_get paths || true)
  [[ -n $RESTIC_REPO ]] || die "no restic repository configured (archway restic init --repo <path> --password-file <file>)" "$EX_PREFLIGHT"
  [[ -n $RESTIC_PASS ]] || die "no restic password file configured" "$EX_PREFLIGHT"
  [[ -r $RESTIC_PASS ]] || die "password file is not readable: $RESTIC_PASS" "$EX_PREFLIGHT"
  have restic || die "restic is not installed (pacman -S restic)" "$EX_PREFLIGHT"
  export RESTIC_REPOSITORY=$RESTIC_REPO
  export RESTIC_PASSWORD_FILE=$RESTIC_PASS
}

# Default set: what a disk failure actually costs. Paths that do not exist are
# skipped rather than failing the whole run.
restic_default_paths() {
  local p
  for p in "$CONFIG_DIR" "$XDG_DATA_HOME/engagements" "$HOME/notes"; do
    [[ -e $p ]] && printf '%s\n' "$p"
  done
}

restic_path_list() {
  if [[ -n ${RESTIC_PATHS// /} ]]; then
    printf '%s' "$RESTIC_PATHS" | tr ',' '\n'
  else
    restic_default_paths
  fi
}

restic_status() {
  local repo=${RESTIC_REPO:-$(restic_conf_get repository || true)}
  local pass=${RESTIC_PASS:-$(restic_conf_get password_file || true)}
  local timer=inactive last=never
  systemctl --user is-active archway-restic.timer > /dev/null 2>&1 && timer=active
  if [[ -r $RESTIC_CONFIG ]] && have restic; then
    last=$(restic snapshots --latest 1 --json 2> /dev/null | grep -o '"time":"[^"]*"' | head -n1 | cut -d'"' -f4 || true)
    last=${last:-never}
  fi
  if ((JSON_OUT)); then
    printf '{"repository":%s,"configured":%s,"timer":"%s","last_snapshot":%s}\n' \
      "$(json_str "${repo:-}")" "$([[ -n $repo && -r $pass ]] && echo true || echo false)" \
      "$timer" "$(json_str "$last")"
    return 0
  fi
  ui_kv "repository" "${repo:-not configured}"
  ui_kv "password" "$([[ -n $pass && -r $pass ]] && echo "readable ($pass)" || echo "missing")"
  ui_kv "timer" "$timer"
  ui_kv "last" "$last"
}

restic_init_cmd() {
  local repo='' pass='' paths=''
  while ((${#ARGS[@]})); do
    case ${ARGS[0]} in
      --repo)
        repo=$(need_value --repo "${ARGS[1]:-}")
        ARGS=("${ARGS[@]:2}")
        ;;
      --password-file)
        pass=$(need_value --password-file "${ARGS[1]:-}")
        ARGS=("${ARGS[@]:2}")
        ;;
      --paths)
        paths=$(need_value --paths "${ARGS[1]:-}")
        ARGS=("${ARGS[@]:2}")
        ;;
      *) die "restic init: unexpected argument '${ARGS[0]}'" "$EX_USAGE" ;;
    esac
  done
  [[ -n $repo ]] || die "usage: archway restic init --repo <path> --password-file <file>" "$EX_USAGE"
  [[ -n $pass ]] || die "restic init needs --password-file (restic never takes a password on the command line here)" "$EX_USAGE"
  [[ -r $pass ]] || die "password file is not readable: $pass" "$EX_USAGE"

  # A dry-run validates the plan; it must work on a machine where restic is not
  # installed yet, which is exactly when the plan is being reviewed.
  if ((DRY_RUN)); then
    ui_note "[dry-run] restic init --repo $repo (password from $pass)"
    ui_note "[dry-run] write $RESTIC_CONFIG (0600)"
    return 0
  fi
  have restic || die "restic is not installed (pacman -S restic)" "$EX_PREFLIGHT"

  RESTIC_REPOSITORY=$repo RESTIC_PASSWORD_FILE=$pass restic init ||
    die "restic init failed (repository already exists?)" "$EX_FAIL"
  restic_conf_set repository "$repo"
  restic_conf_set password_file "$pass"
  [[ -n $paths ]] && restic_conf_set paths "$paths"
  ok "repository initialised; configuration in $RESTIC_CONFIG"
  ui_note "next: archway restic backup"
}

restic_backup_cmd() {
  restic_load
  local -a args=(backup --tag "$RESTIC_DEFAULT_TAGS" --compression auto)
  local -a paths=()
  local p
  while IFS= read -r p; do [[ -n $p ]] && paths+=("$p"); done < <(restic_path_list)
  ((${#paths[@]})) || die "nothing to back up (no paths configured)" "$EX_FAIL"

  if ((DRY_RUN)); then
    ui_note "[dry-run] restic ${args[*]} ${paths[*]}"
    return 0
  fi
  # --one-file-system keeps a mounted share or a container root from turning a
  # 2 GB backup into a 200 GB one.
  restic "${args[@]}" --one-file-system "${paths[@]}" ||
    die "restic backup failed" "$EX_FAIL"
  ok "backup complete"
}

restic_snapshots_cmd() {
  restic_load
  if ((JSON_OUT)); then
    restic snapshots --json
  else
    restic snapshots
  fi
}

restic_restore_cmd() {
  local snapshot=${ARGS[0]:-} target=''
  ARGS=("${ARGS[@]:1}")
  while ((${#ARGS[@]})); do
    case ${ARGS[0]} in
      --target)
        target=$(need_value --target "${ARGS[1]:-}")
        ARGS=("${ARGS[@]:2}")
        ;;
      *) die "restic restore: unexpected argument '${ARGS[0]}'" "$EX_USAGE" ;;
    esac
  done
  [[ -n $snapshot ]] || die "usage: archway restic restore <snapshot> --target <dir>" "$EX_USAGE"
  [[ -n $target ]] || die "restore needs --target; nothing is written over \$HOME implicitly" "$EX_USAGE"
  restic_load
  confirm "Restore snapshot $snapshot into $target?" || die "restore cancelled" "$EX_CANCELLED"
  restic restore "$snapshot" --target "$target" || die "restic restore failed" "$EX_FAIL"
  ok "restored $snapshot into $target"
}

restic_timer_cmd() {
  local action=${ARGS[0]:-status}
  local unit_src="$ARCHWAY_ROOT/dotfiles/dot_config/systemd/user"
  local unit_dst="$XDG_CONFIG_HOME/systemd/user"
  case $action in
    status)
      systemctl --user list-timers --all archway-restic.timer --no-pager || true
      systemctl --user is-enabled archway-restic.timer 2> /dev/null || true
      ;;
    install)
      if ((DRY_RUN)); then
        ui_note "[dry-run] install systemd user units and enable archway-restic.timer"
        return 0
      fi
      ensure_dirs "$unit_dst"
      local unit
      for unit in archway-restic.service archway-restic.timer; do
        if [[ -r $unit_src/$unit ]]; then
          install -m 644 -- "$unit_src/$unit" "$unit_dst/$unit"
        elif [[ ! -e $unit_dst/$unit ]]; then
          die "missing unit: $unit_src/$unit (run 'archway install' first)" "$EX_PREFLIGHT"
        fi
      done
      systemctl --user daemon-reload
      systemctl --user enable --now archway-restic.timer
      ok "daily backup timer enabled"
      ;;
    remove)
      confirm "Disable and remove the Archway backup timer?" || die "cancelled" "$EX_CANCELLED"
      systemctl --user disable --now archway-restic.timer 2> /dev/null || true
      rm -f -- "$unit_dst/archway-restic.timer" "$unit_dst/archway-restic.service"
      systemctl --user daemon-reload
      ok "timer removed (the repository and its snapshots are untouched)"
      ;;
    *) die "usage: archway restic timer [status|install|remove]" "$EX_USAGE" ;;
  esac
}

cmd_restic() {
  parse_common_flags "$@"
  require_not_root
  local sub=${ARGS[0]:-status}
  ARGS=("${ARGS[@]:1}")
  case $sub in
    init) restic_init_cmd ;;
    backup) restic_backup_cmd ;;
    snapshots) restic_snapshots_cmd ;;
    restore) restic_restore_cmd ;;
    check)
      restic_load
      restic check || die "repository check failed" "$EX_FAIL"
      ;;
    timer) restic_timer_cmd ;;
    status) restic_status ;;
    help | *)
      cat << 'EOF'
archway restic — encrypted backups of the files a disk failure would cost

Usage:
  archway restic init --repo <path> --password-file <file> [--paths a,b]
  archway restic backup                 # incremental, tagged "archway"
  archway restic snapshots [--json]
  archway restic restore <snapshot> --target <dir>
  archway restic check
  archway restic timer install|remove|status
  archway restic status [--json]

The password file is read by restic itself; Archway never stores the password
and never prints it. Default paths: ~/.config/archway, engagements and ~/notes.
Nothing is restored into $HOME implicitly — restore always needs --target.
EOF
      ;;
  esac
}
