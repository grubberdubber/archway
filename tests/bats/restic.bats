#!/usr/bin/env bats
# SPDX-License-Identifier: GPL-3.0-or-later

setup() {
  # shellcheck source=../helpers/common.bash
  source "$BATS_TEST_DIRNAME/../helpers/common.bash"
  setup_sandbox
  # shellcheck source=../../lib/restic.sh
  source "$ARCHWAY_ROOT/lib/restic.sh"
  # shellcheck source=../../lib/install.sh
  source "$ARCHWAY_ROOT/lib/install.sh"
  # cmd_export / cmd_import live with the other command handlers.
  # shellcheck source=../../lib/commands.sh
  source "$ARCHWAY_ROOT/lib/commands.sh"
}

teardown() {
  teardown_sandbox
}

@test "restic status is explicit when nothing is configured" {
  run cmd_restic status --json
  assert_eq 0 "$status"
  assert_contains "$output" '"configured":false'
  assert_contains "$output" '"repository":""'
}

@test "restic backup refuses to run without a repository" {
  run cmd_restic backup
  assert_eq 3 "$status"
  assert_contains "$output" "no restic repository configured"
}

@test "restic init --dry-run prints the plan and writes no config" {
  printf 'secret\n' > "$SANDBOX/pw"
  # The plan is reviewable before restic exists on the machine.
  run cmd_restic init --repo "$SANDBOX/repo" --password-file "$SANDBOX/pw" --dry-run
  assert_eq 0 "$status"
  assert_missing "$CONFIG_DIR/restic.conf"
  assert_missing "$SANDBOX/repo"
}

@test "restic init needs a readable password file" {
  run cmd_restic init --repo "$SANDBOX/repo" --password-file "$SANDBOX/missing"
  assert_eq 2 "$status"
  assert_contains "$output" "not readable"
}

@test "restic restore needs --target" {
  run cmd_restic restore latest
  assert_eq 2 "$status"
  assert_contains "$output" "--target"
}

@test "export ships public keys, never private ones" {
  mkdir -p "$HOME/.ssh" "$CONFIG_DIR"
  printf 'PRIVATE KEY\n' > "$HOME/.ssh/id_ed25519"
  printf 'ssh-ed25519 AAAATEST\n' > "$HOME/.ssh/id_ed25519.pub"
  printf 'theme = "jan"\n' > "$CONFIG_DIR/theme.toml"

  run cmd_export --to "$SANDBOX/out.tar.gz"
  assert_eq 0 "$status"
  [[ -f $SANDBOX/out.tar.gz ]] || fail "archive was not created"

  local listing
  listing=$(tar -tzf "$SANDBOX/out.tar.gz")
  assert_contains "$listing" "./ssh/id_ed25519.pub"
  assert_contains "$listing" "./theme.toml"
  run grep -x './ssh/id_ed25519' <<< "$listing"
  assert_eq 1 "$status"
}

@test "import refuses an archive entry that escapes the target" {
  python3 - "$SANDBOX/evil.tar.gz" << 'PY'
import io, sys, tarfile
with tarfile.open(sys.argv[1], "w:gz") as tar:
    info = tarfile.TarInfo("../evil")
    data = b"x"
    info.size = len(data)
    tar.addfile(info, io.BytesIO(data))
PY
  run cmd_import --from "$SANDBOX/evil.tar.gz" --yes
  assert_eq 3 "$status"
  assert_contains "$output" "refusing archive entry"
}

@test "import applies a theme from a well-formed export" {
  mkdir -p "$SANDBOX/payload"
  printf 'host=old\ncreated=now\n' > "$SANDBOX/payload/meta.conf"
  printf 'theme = "jan"\n' > "$SANDBOX/payload/theme.toml"
  tar -czf "$SANDBOX/good.tar.gz" -C "$SANDBOX/payload" .

  run cmd_import --from "$SANDBOX/good.tar.gz" --yes
  assert_eq 0 "$status"
  assert_file_contains "$CONFIG_DIR/theme.toml" 'theme = "jan"'
}
