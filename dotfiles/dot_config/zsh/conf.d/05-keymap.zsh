# SPDX-License-Identifier: GPL-3.0-or-later
# Editing mode and key bindings.
#
# Default is vi: Esc, h/j/k/l, w/b/e, and the usual command-mode editing.
# `keymap emacs` switches the current session only; `keymap save emacs`
# makes it the default for new shells and `keymap reset` returns to vi.
# `ARCHWAY_ZSH_KEYMAP=emacs zsh` overrides one session without saving.
#
# The arrow keys keep the same behaviour in every mode and keymap: up/down
# search history by the prefix already typed, left/right move by character,
# Ctrl+Left/Right jump by word, Home/End go to the line edges. Nothing else
# grabs the arrow keys.

# Atuin owns Ctrl-R in insert/emacs. It also binds `/` in command mode, which
# would replace vim's own history search; restore that one. `--disable-ai`
# keeps `?` free: by default atuin binds it globally, so typing a literal `?`
# in insert mode stopped working.
_archway_atuin_init() {
  (( $+commands[atuin] )) || return 1
  eval "$(atuin init zsh --disable-up-arrow --disable-ai)" || return 1
  if [[ -o zle ]]; then
    # Keep vim's `/` search, and give command mode the same Ctrl-R picker as
    # insert/emacs instead of fzf's history widget. `-vicmd` opens Atuin in
    # normal list navigation, so Esc then Ctrl-R feels like vim.
    bindkey -M vicmd '/' vi-history-search-backward 2> /dev/null || true
    if (( ${+widgets[atuin-search-vicmd]} )); then
      bindkey -M vicmd '^R' atuin-search-vicmd
    elif (( ${+widgets[atuin-search]} )); then
      bindkey -M vicmd '^R' atuin-search
    fi
  fi
  return 0
}

# Nothing to bind when ZLE is not running (scripts, `zsh -c`, cron jobs).
if [[ ! -o zle ]]; then
  return 0
fi

autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search

autoload -Uz edit-command-line
zle -N edit-command-line

# The state file is per user. Respect an explicit override so tests and
# containers can use a throwaway path without touching the live preference.
typeset -g ARCHWAY_KEYMAP_FILE="${ARCHWAY_KEYMAP_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/archway/zsh-keymap}"

_archway_bind_common() {
  local keymap=$1
  bindkey -M "$keymap" '^[[A' up-line-or-beginning-search
  bindkey -M "$keymap" '^[[B' down-line-or-beginning-search
  bindkey -M "$keymap" '^[[C' forward-char
  bindkey -M "$keymap" '^[[D' backward-char
  bindkey -M "$keymap" '^[[1;5C' forward-word
  bindkey -M "$keymap" '^[[1;5D' backward-word
  bindkey -M "$keymap" '^[[H' beginning-of-line
  bindkey -M "$keymap" '^[[F' end-of-line
  bindkey -M "$keymap" '^[[1~' beginning-of-line
  bindkey -M "$keymap" '^[[4~' end-of-line
  bindkey -M "$keymap" '^[[3~' delete-char
  # Backspace: vi command mode binds it to `vi-backward-char` (move only), which
  # is why deleting did nothing after Esc. Delete backwards in every keymap.
  bindkey -M "$keymap" '^?' backward-delete-char
  bindkey -M "$keymap" '^H' backward-delete-char
  bindkey -M "$keymap" '^W' backward-kill-word
  bindkey -M "$keymap" '^X^E' edit-command-line
}

# Readline keys people use in every terminal. zsh's vi insert mode leaves
# Ctrl+A/E/K/Y unbound (they self-insert), so they felt broken after switching
# to vi. Command mode keeps vim semantics; insert mode and emacs get these.
_archway_bind_readline() {
  local keymap=$1
  bindkey -M "$keymap" '^A' beginning-of-line
  bindkey -M "$keymap" '^E' end-of-line
  bindkey -M "$keymap" '^K' kill-line
  bindkey -M "$keymap" '^U' backward-kill-line
  bindkey -M "$keymap" '^Y' yank
  bindkey -M "$keymap" '^L' clear-screen
}

_archway_bind_vi() {
  bindkey -M viins '^[[Z' reverse-menu-complete
  # Command mode keeps vim's own operations: `v` enters visual mode, `H`/`M`/`L`
  # move through history, `0`/`$` jump to the line edges and `u` undoes. Ctrl-R
  # is Atuin when it is installed, so redo also stays on Ctrl-X Ctrl-R.
  bindkey -M vicmd 'u' undo
  bindkey -M vicmd '^R' redo
  bindkey -M vicmd '^X^R' redo
  bindkey -M vicmd '^W' backward-kill-word
}

# Beam in insert mode and a solid block in command mode: the shape says which
# mode the line editor is in, so a command typed in normal mode is obvious
# before it runs. Terminals that do not speak DECSCUSR are skipped.
_archway_cursor_shape() {
  [[ -o interactive ]] || return 0
  case $TERM in
    xterm* | screen* | tmux* | foot* | kitty* | wezterm* | alacritty* | ghostty*) ;;
    *) return 0 ;;
  esac
  # Command, visual and operator-pending modes are all "not inserting", so
  # they all get the block, exactly as vim draws them.
  case ${KEYMAP-} in
    vicmd | visual | viopp) print -n '\e[2 q' ;;
    *) print -n '\e[6 q' ;;
  esac
}

# The mode is shown by the prompt symbol starship draws (`❯❯` green in insert,
# yellow in command mode). An extra `zle -M` banner was tried and removed:
# repainting the message area on every Esc/i ate the lines above the prompt when
# the keys were pressed repeatedly.
_archway_keymap_select() {
  _archway_cursor_shape
}

zle -N zle-keymap-select _archway_keymap_select

_archway_line_init() {
  _archway_cursor_shape
}

zle -N zle-line-init _archway_line_init

_archway_keymap_read() {
  local mode=${ARCHWAY_ZSH_KEYMAP-}
  if [[ -z $mode && -r $ARCHWAY_KEYMAP_FILE ]]; then
    read -r mode < "$ARCHWAY_KEYMAP_FILE" 2> /dev/null
  fi
  # An unknown or empty value falls back to the safe default, never to emacs.
  case $mode in
    emacs) print -r -- emacs ;;
    *) print -r -- vi ;;
  esac
}

typeset -g ARCHWAY_KEYMAP=$(_archway_keymap_read)

# apply <vi|emacs> [reinit-atuin]
# The initial call runs before 30-tools, so it must not initialise atuin yet;
# fzf-tab and zoxide have to bind first. A later `keymap` switch does need to
# re-run the integration so Ctrl-R lands in the new keymap.
_archway_keymap_apply() {
  local mode=$1 reinit=${2:-0}
  ARCHWAY_KEYMAP=$mode
  if [[ $mode == vi ]]; then
    # 0.1 s (KEYTIMEOUT is in hundredths of a second). At 1 ms every multi-key
    # vi command (`dw`, `ciw`, `d$`, `gu`, `^X^R`) timed out and only single
    # strokes worked; 10 keeps Esc instant for a human while leaving room for
    # the second key.
    KEYTIMEOUT=10
    bindkey -v
  else
    # Esc is the Meta prefix in emacs; a 10 ms timeout would break Meta-x.
    KEYTIMEOUT=40
    bindkey -e
  fi
  _archway_bind_common viins
  _archway_bind_common vicmd
  _archway_bind_common emacs
  _archway_bind_readline viins
  _archway_bind_readline emacs
  # fzf binds Ctrl-R in every keymap. Re-assert vim's map after it; atuin
  # below replaces command-mode Ctrl-R with its normal-mode picker when it is
  # installed, and redo stays on Ctrl-X Ctrl-R.
  _archway_bind_vi
  if (( reinit )); then
    if ! _archway_atuin_init; then
      bindkey -M viins '^R' history-incremental-search-backward
      bindkey -M emacs '^R' history-incremental-search-backward
    fi
  fi
}

# Final pass after fzf, fzf-tab, sheldon and atuin have bound their keys.
# Without it, fzf's `bindkey -M vicmd '^R' fzf-history-widget` survives in vi
# command mode and Ctrl-R opens the wrong picker instead of vim's redo.
_archway_keymap_finalize() {
  _archway_bind_common viins
  _archway_bind_common vicmd
  _archway_bind_common emacs
  _archway_bind_readline viins
  _archway_bind_readline emacs
  _archway_bind_vi
  if ! _archway_atuin_init; then
    bindkey -M viins '^R' history-incremental-search-backward
    bindkey -M emacs '^R' history-incremental-search-backward
  fi
}

_archway_keymap_apply "$ARCHWAY_KEYMAP"

_keymap_usage() {
  print -u2 -- 'usage: keymap [vi|emacs|status|reset|save vi|emacs]'
  return 2
}

keymap() {
  local action=${1:-status} mode=${2:-}
  case $action in
    vi | emacs)
      _archway_keymap_apply "$action" 1
      print -r -- "keymap: $action (this session; 'keymap save $action' persists)"
      ;;
    save)
      [[ $mode == vi || $mode == emacs ]] || {
        _keymap_usage
        return 2
      }
      mkdir -p -- "${ARCHWAY_KEYMAP_FILE:h}" || return 1
      print -r -- "$mode" >| "$ARCHWAY_KEYMAP_FILE" || return 1
      _archway_keymap_apply "$mode" 1
      print -r -- "keymap: $mode (saved)"
      ;;
    reset)
      command rm -f -- "$ARCHWAY_KEYMAP_FILE"
      _archway_keymap_apply vi 1
      print -r -- 'keymap: vi (default; saved preference removed)'
      ;;
    '' | status)
      print -r -- "keymap: $ARCHWAY_KEYMAP"
      ;;
    *)
      _keymap_usage
      ;;
  esac
}
