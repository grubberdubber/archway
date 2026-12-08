#!/usr/bin/env bats
# SPDX-License-Identifier: GPL-3.0-or-later
# End-to-end checks for the zsh keymap: keys go through a real terminal, so
# this catches bindings that look right in the file but do not fire.
#
# tmux is used as a disposable PTY; the suite skips when it is not installed.

load '../helpers/common'

KEYMAP_FILE="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/05-keymap.zsh"

setup() {
  if ! command -v tmux > /dev/null 2>&1; then
    skip 'tmux is not installed'
  fi
  setup_sandbox
  # Never let the suite write the developer's real keymap preference. The
  # module honours this override, so `keymap vi`/`keymap save` stay in $HOME.
  export ARCHWAY_KEYMAP_FILE="$HOME/.config/archway/zsh-keymap"
  TMUX_SOCKET="awkey-$BATS_TEST_NUMBER-$$"
  tmux -L "$TMUX_SOCKET" new-session -d -s t -x 100 -y 10 "zsh -f -i"
  sleep 0.6
  tmux -L "$TMUX_SOCKET" send-keys -t t \
    "PS1='> '; HISTSIZE=0; source $KEYMAP_FILE; keymap vi" Enter
  sleep 0.6
}

teardown() {
  if command -v tmux > /dev/null 2>&1 && [[ -n ${TMUX_SOCKET-} ]]; then
    tmux -L "$TMUX_SOCKET" kill-server 2> /dev/null || true
  fi
  teardown_sandbox
}

# Send literal text (`-l`) so tmux does not interpret it as key names.
type_text() { tmux -L "$TMUX_SOCKET" send-keys -l -t t "$1"; }
press() { tmux -L "$TMUX_SOCKET" send-keys -t t "$@"; }
# Last non-empty line of the pane, where the prompt lives.
current_line() {
  tmux -L "$TMUX_SOCKET" capture-pane -p -t t |
    grep -v '^[[:space:]]*$' | tail -n 1
}
pane_text() {
  tmux -L "$TMUX_SOCKET" capture-pane -p -t t
}
# Ctrl-C discards the pending line in every keymap.
clear_line() {
  press C-c
  sleep 0.1
}

@test "vi insert: Ctrl-A and Ctrl-E move to the line edges" {
  type_text 'hello'
  press C-a
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> Xhello'
  clear_line
  type_text 'hello'
  press C-a
  press C-e
  type_text 'Y'
  sleep 0.2
  assert_contains "$(current_line)" '> helloY'
}

@test "vi insert: Ctrl-K kills to the end and Ctrl-W a word" {
  type_text 'hello world'
  press C-a
  type_text 'abc'
  press C-k
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> abcX'
  clear_line
  type_text 'hello world'
  press C-w
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> hello X'
}

@test "vi insert: Ctrl-Left jumps a word and Backspace deletes" {
  type_text 'one two'
  type_text $'\e[1;5D'
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> one Xtwo'
  clear_line
  type_text 'abc'
  press BSpace
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> abX'
}

@test "vi command: Esc then Backspace deletes and x deletes under the cursor" {
  type_text 'abc'
  press Escape
  press BSpace
  sleep 0.2
  assert_contains "$(current_line)" '> ac'
  clear_line
  type_text 'abc'
  press Escape
  type_text 'x'
  sleep 0.2
  assert_contains "$(current_line)" '> ab'
}

@test "vi command: u undoes and Ctrl-X Ctrl-R redoes" {
  type_text 'abc'
  press Escape
  type_text 'x'
  type_text 'u'
  sleep 0.2
  assert_contains "$(current_line)" '> abc'
  # Ctrl-R belongs to Atuin when it is installed; redo stays on Ctrl-X Ctrl-R.
  press C-x
  press C-r
  sleep 0.2
  assert_contains "$(current_line)" '> ab'
}

@test "emacs keymap: Ctrl-A, Ctrl-E and Ctrl-W work" {
  press C-c
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap emacs' Enter
  sleep 0.3
  type_text 'hello'
  press C-a
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> Xhello'
  clear_line
  type_text 'hello world'
  press C-w
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> hello X'
}

@test "vi is the default: KEYTIMEOUT=10 and no saved preference is written" {
  type_text 'echo "mode=$ARCHWAY_KEYMAP timeout=$KEYTIMEOUT"'
  press Enter
  sleep 0.2
  assert_contains "$(pane_text)" 'mode=vi timeout=10'
  [[ ! -e $ARCHWAY_KEYMAP_FILE ]]
}

@test "emacs keymap: Alt-B/Alt-F move by word and Ctrl-D deletes" {
  press C-c
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap emacs' Enter
  sleep 0.3
  type_text 'one two'
  type_text $'\eb'
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> one Xtwo'
  clear_line
  type_text 'one two'
  type_text $'\eb'
  type_text $'\ef'
  type_text 'Y'
  sleep 0.2
  assert_contains "$(current_line)" '> one twoY'
  clear_line
  type_text 'abc'
  press C-a
  press C-d
  sleep 0.2
  assert_contains "$(current_line)" '> bc'
}

@test "emacs keymap: Ctrl-K, Ctrl-U and Ctrl-Y edit the line" {
  press C-c
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap emacs' Enter
  sleep 0.3
  type_text 'hello world'
  press C-a
  press C-k
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> X'
  press C-y
  sleep 0.2
  assert_contains "$(current_line)" '> Xhello world'
  press C-u
  type_text 'Z'
  sleep 0.2
  assert_contains "$(current_line)" '> Z'
}

@test "keymap emacs is session-only, sets KEYTIMEOUT=40 and keeps Ctrl-A" {
  press C-c
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap emacs' Enter
  sleep 0.3
  type_text 'echo "mode=$ARCHWAY_KEYMAP timeout=$KEYTIMEOUT"'
  press Enter
  sleep 0.2
  assert_contains "$(pane_text)" 'mode=emacs timeout=40'
  [[ ! -e $ARCHWAY_KEYMAP_FILE ]]
  type_text 'hello'
  press C-a
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> Xhello'
}

@test "keymap save persists and keymap reset returns to vi" {
  press C-c
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap save emacs' Enter
  sleep 0.3
  assert_file_contains "$ARCHWAY_KEYMAP_FILE" 'emacs'
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap reset' Enter
  sleep 0.3
  [[ ! -e $ARCHWAY_KEYMAP_FILE ]]
  tmux -L "$TMUX_SOCKET" send-keys -t t 'keymap status' Enter
  sleep 0.2
  assert_contains "$(pane_text)" 'keymap: vi'
}

@test "vi command: 0 and dw delete the first word" {
  type_text 'foo bar'
  press Escape
  type_text '0'
  type_text 'dw'
  sleep 0.3
  assert_contains "$(current_line)" '> bar'
}

@test "vi command: cw changes a word and returns to insert" {
  type_text 'foo bar'
  press Escape
  type_text '0'
  type_text 'cw'
  type_text 'baz'
  press Escape
  sleep 0.3
  assert_contains "$(current_line)" '> baz bar'
}

@test "vi command: \$, A and I move and edit the right end" {
  type_text 'abc'
  press Escape
  type_text '0'
  type_text '$'
  type_text 'A'
  type_text 'd'
  press Escape
  sleep 0.3
  assert_contains "$(current_line)" '> abcd'
  clear_line
  type_text 'abc'
  press Escape
  type_text 'I'
  type_text 'z'
  press Escape
  sleep 0.3
  assert_contains "$(current_line)" '> zabc'
}

@test "vi command: x and p cut and paste a character" {
  type_text 'abc'
  press Escape
  type_text 'x'
  type_text 'p'
  sleep 0.3
  assert_contains "$(current_line)" '> abc'
}

@test "vi command: r replaces the character under the cursor" {
  type_text 'abc'
  press Escape
  type_text '0'
  type_text 'rX'
  sleep 0.3
  assert_contains "$(current_line)" '> Xbc'
}

@test "vi command: visual mode is available on v" {
  type_text 'foo bar'
  press Escape
  type_text '0'
  # `v` must start zsh's visual mode (not open an editor). zsh's visual map has
  # no `d`; the text object `aw` plus `x` deletes the selected word.
  type_text 'vaw'
  type_text 'x'
  sleep 0.3
  assert_contains "$(current_line)" '> bar'
}

@test "vi insert: Ctrl-U kills to the beginning and Ctrl-Y yanks it back" {
  type_text 'hello'
  press C-u
  type_text 'X'
  sleep 0.2
  assert_contains "$(current_line)" '> X'
  press C-y
  sleep 0.2
  assert_contains "$(current_line)" '> Xhello'
}
