#!/usr/bin/env bats
# SPDX-License-Identifier: GPL-3.0-or-later

setup() {
  # shellcheck source=../helpers/common.bash
  source "$BATS_TEST_DIRNAME/../helpers/common.bash"
  setup_sandbox
  VPN="$ARCHWAY_ROOT/applets/vpn/vpn.sh"
  LAB="$ARCHWAY_ROOT/applets/lab/lab.sh"
  NOTES="$ARCHWAY_ROOT/applets/notes/notes.sh"
  NIGHT="$ARCHWAY_ROOT/applets/nightlight/nightlight.sh"
  SCRATCH="$ARCHWAY_ROOT/applets/scratchpad/scratchpad.sh"
  TASKS="$ARCHWAY_ROOT/applets/tasks/tasks.sh"
}

teardown() {
  teardown_sandbox
}

# ------------------------------------------------------------------- vpn -----

mock_nmcli() {
  mock_cmd nmcli 'case "$*" in
  *"connection show --active"*) printf "%s\n" "lab:vpn" ;;
  *"connection show"*) printf "%s\n" "lab:vpn" "home:wifi" ;;
  *) printf "%s\n" "$*" >> "$HOME/nmcli.log" ;;
esac'
}

@test "vpn lists only VPN and WireGuard profiles" {
  mock_nmcli
  run "$VPN" list
  assert_eq 0 "$status"
  assert_contains "$output" "lab"
  [[ $output != *home* ]] || fail "a plain Wi-Fi profile was listed as a VPN"
}

@test "vpn up pins never-default before connecting" {
  mock_nmcli
  run "$VPN" up lab --dry-run
  assert_eq 0 "$status"
  assert_contains "$output" "never-default"
  assert_contains "$output" "nmcli connection up"
  # --dry-run never reaches NetworkManager.
  assert_missing "$HOME/nmcli.log"
}

@test "vpn up refuses an unknown profile" {
  mock_nmcli
  run "$VPN" up nope
  assert_eq 4 "$status"
  assert_contains "$output" "no such VPN profile"
}

@test "vpn only touches never-default when asked" {
  mock_nmcli
  run env ALLOW_DEFAULT=0 "$VPN" up lab --allow-default-route --dry-run
  assert_eq 0 "$status"
  [[ $output != *never-default* ]] || fail "--allow-default-route still pinned never-default"
}

# ------------------------------------------------------------------- lab -----

mock_distrobox() {
  mock_cmd distrobox 'case "$1" in
  list) printf "ID | NAME | STATUS | IMAGE\n1 | lab-old | Up | kali\n" ;;
  *) printf "%s\n" "$*" >> "$HOME/lab.log" ;;
esac'
}

@test "lab list shows only its own containers" {
  mock_distrobox
  mock_cmd distrobox 'case "$1" in
  list) printf "ID | NAME | STATUS | IMAGE\n1 | lab-old | Up | kali\n2 | personal | Up | fedora\n" ;;
  *) : ;;
esac'
  run "$LAB" list
  assert_eq 0 "$status"
  assert_contains "$output" "lab-old"
  [[ $output != *personal* ]] || fail "lab listed a container it does not own"
}

@test "lab create dry-run never calls distrobox create" {
  mock_distrobox
  run "$LAB" create acme --image docker.io/kalilinux/kali-rolling --dry-run
  assert_eq 0 "$status"
  assert_contains "$output" "distrobox create --name lab-acme"
  assert_missing "$HOME/lab.log"
}

@test "lab rejects a name it would not own" {
  mock_distrobox
  run "$LAB" create Bad_Name --image kali
  assert_eq 2 "$status"
  assert_contains "$output" "invalid name"
}

@test "lab rm requires the container name without --yes" {
  mock_distrobox
  run bash -c 'printf "wrong\n" | "$1" rm old' _ "$LAB"
  assert_eq 4 "$status"
  assert_contains "$output" "cancelled"
}

# ----------------------------------------------------------------- tasks -----

@test "tasks add keeps the description as one quoted argument" {
  mock_cmd task 'printf "%s\n" "$*" >> "$HOME/task.log"'
  run "$TASKS" add "fix the parser" project:acme
  assert_eq 0 "$status"
  assert_file_contains "$HOME/task.log" "add fix the parser project:acme"
}

@test "tasks done refuses an id that is not numeric" {
  mock_cmd task 'printf "%s\n" "$*" >> "$HOME/task.log"'
  run "$TASKS" done --purge
  assert_eq 2 "$status"
  assert_missing "$HOME/task.log"
}

@test "tasks count prints pending, due and overdue from task" {
  mock_cmd task 'if [[ $* == *count* ]]; then printf "4\n"; fi'
  run "$TASKS" --json count
  assert_eq 0 "$status"
  assert_eq '{"pending":4,"due":4,"overdue":4}' "$output"
}

@test "tasks --dry-run never writes a task" {
  mock_cmd task 'printf "%s\n" "$*" >> "$HOME/task.log"'
  run "$TASKS" --dry-run add "test"
  assert_eq 0 "$status"
  assert_contains "$output" "[dry-run] task add test"
  assert_missing "$HOME/task.log"
}

# ----------------------------------------------------------------- notes -----

@test "notes add writes a timestamped line into the engagement" {
  mkdir -p "$SANDBOX/eng"
  run env ENG_DIR="$SANDBOX/eng" "$NOTES" add "admin panel without auth"
  assert_eq 0 "$status"
  local file="$SANDBOX/eng/notes/$(date +%F).md"
  assert_file_contains "$file" "admin panel without auth"
  assert_file_contains "$file" "## Log"
  run stat -c '%a' "$SANDBOX/eng/notes"
  assert_eq 700 "$output"
}

@test "notes open --print-path creates today's note without opening an editor" {
  run env NOTES_DIR="$SANDBOX/notes" EDITOR=/bin/false "$NOTES" open --print-path
  assert_eq 0 "$status"
  assert_contains "$output" "$(date +%F).md"
  [[ -f $output ]] || fail "the note file was not created"
  assert_file_contains "$output" "# $(date +%F)"
}

@test "notes refuses an empty body" {
  run env NOTES_DIR="$SANDBOX/notes" "$NOTES" add
  assert_eq 2 "$status"
}

# ------------------------------------------------------------- nightlight ----

@test "nightlight toggles hyprsunset and remembers the state" {
  mock_cmd hyprctl 'printf "%s\n" "$*" >> "$HOME/hyprctl.log"'
  run env XDG_STATE_HOME="$SANDBOX/state" "$NIGHT" toggle
  assert_eq 0 "$status"
  assert_file_contains "$HOME/hyprctl.log" "hyprsunset temperature 4000"
  assert_file_contains "$SANDBOX/state/archway/nightlight.state" "state=on"

  run env XDG_STATE_HOME="$SANDBOX/state" "$NIGHT" toggle
  assert_eq 0 "$status"
  assert_file_contains "$HOME/hyprctl.log" "hyprsunset identity"
}

@test "nightlight rejects a temperature outside the sane range" {
  mock_cmd hyprctl 'true'
  run "$NIGHT" on --kelvin 200
  assert_eq 2 "$status"
}

# ------------------------------------------------------------- scratchpad ----

@test "scratchpad dry-run prints the spawn and the toggle" {
  command -v jq > /dev/null || skip "jq is not installed"
  mock_cmd hyprctl 'case "$1" in
  clients) printf "[]\n" ;;
  *) printf "%s\n" "$*" >> "$HOME/hyprctl.log" ;;
esac'
  run "$SCRATCH" term --dry-run
  assert_eq 0 "$status"
  assert_contains "$output" "kitty --class scratch-term"
  assert_contains "$output" "togglespecialworkspace term"
  assert_missing "$HOME/hyprctl.log"
}

@test "archway-preview marks git changes left of the line numbers" {
  command -v git > /dev/null || skip "git is not installed"
  command -v bat > /dev/null || skip "bat is not installed"
  local repo="$BATS_TEST_TMPDIR/repo" preview="$ARCHWAY_ROOT/dotfiles/dot_local/bin/executable_archway-preview"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email test@example.invalid
  git -C "$repo" config user.name Test
  printf 'alpha\nbeta\ngamma\ndelta\n' > "$repo/file.txt"
  git -C "$repo" add file.txt
  git -C "$repo" commit -qm init
  printf 'alpha\nBETA\ngamma\nnew line\ndelta\n' > "$repo/file.txt"

  run env NO_COLOR=1 "$preview" "$repo/file.txt"
  assert_eq 0 "$status"
  # The marker is the first visible character, before the line number.
  assert_contains "$output" '~    2 │ BETA'
  assert_contains "$output" '+    4 │ new line'
  assert_contains "$output" ' +2   -1   ~1 '
  # The raw diff header is not printed over the code.
  run grep -F 'diff --git' <<< "$output"
  assert_eq 1 "$status"

  # An untracked file is all additions, never an empty count.
  printf 'one\ntwo\n' > "$repo/new.txt"
  run env NO_COLOR=1 "$preview" "$repo/new.txt"
  assert_eq 0 "$status"
  assert_contains "$output" ' +2   -0   ~0 '
  assert_contains "$output" '+    1 │ one'
}

@test "scratchpad notes opens the notes applet in a terminal" {
  command -v jq > /dev/null || skip "jq is not installed"
  mock_cmd hyprctl 'case "$1" in
  clients) printf "[]\n" ;;
  *) : ;;
esac'
  run "$SCRATCH" notes --dry-run
  assert_eq 0 "$status"
  assert_contains "$output" "scratch-notes"
  assert_contains "$output" "applet notes open"
}
