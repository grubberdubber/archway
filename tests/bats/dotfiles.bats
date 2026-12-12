#!/usr/bin/env bats
# SPDX-License-Identifier: GPL-3.0-or-later

setup() {
  # shellcheck source=../helpers/common.bash
  source "$BATS_TEST_DIRNAME/../helpers/common.bash"
  setup_sandbox
  # shellcheck source=../../lib/install.sh
  source "$ARCHWAY_ROOT/lib/install.sh"
}

teardown() {
  teardown_sandbox
}

@test "a target maps back to the chezmoi source path with dot_ prefixes" {
  assert_eq "$ARCHWAY_ROOT/dotfiles/dot_config/zsh/dot_zshrc" \
    "$(dotfiles_target_source "$HOME/.config/zsh/.zshrc")"
  assert_eq "$ARCHWAY_ROOT/dotfiles/dot_local/share/x/y" \
    "$(dotfiles_target_source "$HOME/.local/share/x/y")"
  run dotfiles_target_source "/etc/hosts"
  assert_eq 1 "$status"
}

@test "every zsh conf module parses" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local file
  for file in "$ARCHWAY_ROOT"/dotfiles/dot_config/zsh/conf.d/*.zsh; do
    run zsh -n "$file"
    assert_eq 0 "$status" "$file did not parse"
  done
}

@test "workflow helpers are valid zsh and stay local" {
  # The Arch CI container ships bash only; the check runs on a real Arch host.
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local helpers="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run zsh -n "$helpers"
  assert_eq 0 "$status"
  run zsh -f -c 'source "$1"; print -n "a b&c" | urlenc' _ "$helpers"
  assert_eq 0 "$status"
  assert_eq "a%20b%26c" "$output"
  # No helper may open an inbound socket on every interface.
  run grep -n 'http\.server.*0\.0\.0\.0' "$helpers"
  assert_eq 1 "$status"
  run grep -nF -- '--bind 127.0.0.1' "$helpers"
  assert_eq 0 "$status"
}

@test "the keymap module defaults to vi and keeps the arrow keys" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local keymap_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/05-keymap.zsh"
  run zsh -n "$keymap_file"
  assert_eq 0 "$status"
  # Vi is the default, and both keymaps get the same arrow behaviour.
  run grep -qF "bindkey -v" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "KEYTIMEOUT=10" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "KEYTIMEOUT=40" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "'^[[A' up-line-or-beginning-search" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "_archway_bind_common viins" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "_archway_bind_common vicmd" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "bindkey -M vicmd 'u' undo" "$keymap_file"
  assert_eq 0 "$status"
  # vim's own command-mode keys stay vim's: `v` enters visual mode, `H`/`L` move
  # through history, and editing the line stays on Ctrl-X Ctrl-E.
  run grep -qF "bindkey -M vicmd 'v'" "$keymap_file"
  assert_eq 1 "$status"
  run grep -qF "bindkey -M vicmd 'H'" "$keymap_file"
  assert_eq 1 "$status"
  run grep -qF "'^X^E' edit-command-line" "$keymap_file"
  assert_eq 0 "$status"
  # The cursor shape follows the mode: beam while inserting, block in vicmd.
  run grep -qF "print -n '\\e[2 q'" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "print -n '\\e[6 q'" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "vicmd | visual | viopp) print -n '\\e[2 q'" "$keymap_file"
  assert_eq 0 "$status"
  # Backspace must delete in command mode, where zsh binds it to move-only.
  run grep -qF "'^?' backward-delete-char" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "'^H' backward-delete-char" "$keymap_file"
  assert_eq 0 "$status"
  # Readline keys stay usable in insert mode, where zsh leaves them unbound.
  run grep -qF "'^A' beginning-of-line" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "'^K' kill-line" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF '_archway_bind_readline viins' "$keymap_file"
  assert_eq 0 "$status"
  # Atuin must not steal `?` or vim's `/`, and the mode switch is explicit.
  run grep -qF -- '--disable-ai' "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "vi-history-search-backward" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "atuin-search-vicmd" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "keymap save" "$keymap_file"
  assert_eq 0 "$status"
  run grep -qF "keymap reset" "$keymap_file"
  assert_eq 0 "$status"
  # The mode is shown by the prompt symbol, not by repainting the message area.
  run grep -qF "zle -M '" "$keymap_file"
  assert_eq 1 "$status"
  # Sourcing it in a non-interactive shell must not fail on ZLE widgets.
  run zsh -f -c 'source "$1"; print ok' _ "$keymap_file"
  assert_eq 0 "$status"
  assert_eq "ok" "$output"
}

@test "aliases stay explicit and predictable" {
  local aliases_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/20-aliases.zsh"
  # cat, rm, cp and mv are never replaced.
  for name in cat rm cp mv; do
    run grep -qE "alias ${name}='" "$aliases_file"
    assert_eq 1 "$status"
  done
  # ripgrep keeps its defaults; hidden files need the explicit rgf.
  run grep -qE '^alias rg=' "$aliases_file"
  assert_eq 0 "$status"
  run grep -qE '^alias rg=.*--hidden' "$aliases_file"
  assert_eq 1 "$status"
  assert_file_contains "$aliases_file" "alias ll='eza -la"
  assert_file_contains "$aliases_file" '--git'
  assert_file_contains "$aliases_file" "alias la='eza -a"
  # du/top are not silently swapped for dust/btop.
  run grep -qE '^alias (du|top)=' "$aliases_file"
  assert_eq 1 "$status"
}

@test "Thunar has one settings source, tuned for the reference screen" {
  local xfconf="$ARCHWAY_ROOT/dotfiles/dot_config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml"
  assert_file_contains "$xfconf" 'name="misc-use-csd" type="bool" value="false"'
  assert_file_contains "$xfconf" 'THUNAR_THUMBNAIL_MODE_LOCAL_ONLY'
  assert_file_contains "$xfconf" 'name="last-window-width" type="int" value="1080"'
  assert_file_contains "$xfconf" 'name="last-window-height" type="int" value="640"'
  assert_file_contains "$xfconf" 'THUNAR_DATE_STYLE_ISO'
  # A permanent single tab repeated the folder name from the location bar.
  assert_file_contains "$xfconf" 'name="misc-always-show-tabs" type="bool" value="false"'
  # The tree pane is what makes the hierarchy keyboard-navigable.
  assert_file_contains "$xfconf" 'THUNAR_SIDEPANE_TREE'
  assert_file_contains "$xfconf" 'name="last-separator-position" type="int" value="210"'
  assert_file_contains "$xfconf" 'name="last-sort-column" type="string" value="THUNAR_COLUMN_NAME"'
  # Preview is on, but thumbnails stay local: no network-mount churn.
  assert_file_contains "$xfconf" 'name="last-image-preview-visible" type="bool" value="true"'
  # Ctrl+L shows the full path once: title is the file, tab is the folder.
  assert_file_contains "$xfconf" 'THUNAR_WINDOW_TITLE_STYLE_FILE_NAME'
  assert_file_contains "$xfconf" 'name="misc-full-path-in-tab-title" type="bool" value="false"'
  assert_file_contains "$xfconf" 'name="misc-small-toolbar-icons" type="bool" value="false"'
  # Thunar never read the old per-app copy, and its values contradicted these.
  [[ ! -e $ARCHWAY_ROOT/dotfiles/dot_config/Thunar/thunar.xml ]]
  # GTK apps start from a neutral dark base so the palette wins everywhere.
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" 'GTK_THEME", "Adwaita:dark'
  # Recent locations are one keypress away, and the generated cheatsheet agrees.
  assert_file_contains "$ARCHWAY_ROOT/keybinds/keybinds.toml" 'id = "recent-files"'
  assert_file_contains "$ARCHWAY_ROOT/keybinds/keybinds.toml" 'thunar recent:///'
  assert_file_contains "$ARCHWAY_ROOT/docs/keybinds.md" 'thunar recent:///'
}

@test "waybar is supervised as a single user service" {
  local override="$ARCHWAY_ROOT/dotfiles/dot_config/systemd/user/waybar.service.d/override.conf"
  assert_file_contains "$override" "Restart=always"
  assert_file_contains "$override" "RestartSec=1"
  # One managed bar: a compositor reload must not spawn a second one.
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" \
    'systemctl --user start waybar.service'
}

@test "Thunar custom actions cover developer and analyst workflows" {
  local uca="$ARCHWAY_ROOT/dotfiles/dot_config/Thunar/uca.xml"
  [[ -f $uca ]]
  for name in "Open Terminal Here" "Git Status Here" "Git Log Here" \
    "Copy Path" "Copy Relative Path" "Copy Name" "Open in New Tab" \
    "SHA-256" "Inspect Metadata" "Hex Preview" "Strings" "Binwalk" \
    "Extract Here"; do
    assert_file_contains "$uca" "<name>$name</name>"
  done
  # The four most used actions are reachable without opening the context menu,
  # and no accelerator is bound twice (Thunar would only fire one of them).
  for accel in '&lt;Control&gt;&lt;Alt&gt;t' '&lt;Control&gt;&lt;Alt&gt;y' \
    '&lt;Control&gt;&lt;Alt&gt;n' '&lt;Control&gt;&lt;Shift&gt;c'; do
    run grep -cF "<accelerator>${accel}</accelerator>" "$uca"
    assert_eq 1 "$output"
  done
  # Every action has a stable unique-id, so Thunar does not renumber them.
  run grep -c '<unique-id>archway-' "$uca"
  assert_eq 0 "$status"
  run grep -c '</action>' "$uca"
  [[ $output -ge 11 ]]
  # The file must close, not be truncated mid-action.
  run tail -n 1 "$uca"
  assert_eq '</actions>' "$output"
}

@test "y keeps the shell in yazi's last directory" {
  local wf="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run grep -qF 'yazi --cwd-file="$tmp"' "$wf"
  assert_eq 0 "$status"
  run grep -qF 'builtin cd -- "$dir"' "$wf"
  assert_eq 0 "$status"
  # Yazi's own config stays user-owned; only the theme is generated.
  assert_file_contains "$ARCHWAY_ROOT/docs/yazi.md" 'theme.toml'
  assert_file_contains "$ARCHWAY_ROOT/docs/yazi.md" 'not written by Archway'
}

@test "Super+Shift+F is a translucent overlay, not a resize" {
  assert_file_contains "$ARCHWAY_ROOT/keybinds/keybinds.toml" 'id = "window-overlay"'
  assert_file_contains "$ARCHWAY_ROOT/keybinds/keybinds.toml" 'applet window overlay'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" 'name = "floating-translucent"'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" 'opacity = "0.93 0.90"'
  # The browser's in-process picker opts out: opaque, centred and bounded.
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" 'name = "browser-file-chooser"'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/hyprland.lua" 'opacity = "1.0 1.0"'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/conf.d/20-keybinds.lua" 'SUPER + SHIFT + F'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/hypr/conf.d/20-keybinds.lua" 'applet window overlay'
}

@test "security lab stays isolated and installs no offensive tooling" {
  local profile="$ARCHWAY_ROOT/profiles/security-lab/profile.conf"
  assert_file_contains "$profile" 'security_profile=yes'
  assert_file_contains "$profile" 'security-lab'
  assert_file_contains "$ARCHWAY_ROOT/packages/optional/security-lab.txt" 'qemu-full'
  assert_file_contains "$ARCHWAY_ROOT/packages/optional/security-lab.txt" 'distrobox'
  assert_file_contains "$ARCHWAY_ROOT/docs/security-lab.md" 'What Archway deliberately does not install'
  # The lab host manifest must not smuggle offensive tools in.
  run grep -qiE '^(burpsuite|burp|metasploit|msfconsole|blackarch|seclists|hashcat|john|hydra)' \
    "$ARCHWAY_ROOT/packages/optional/security-lab.txt"
  assert_eq 1 "$status"
  # ...and every id resolves: optional manifests are addressable by id.
  run grep -qF 'PACKAGES_DIR/optional/$id.txt' "$ARCHWAY_ROOT/lib/packages.sh"
  assert_eq 0 "$status"
}

@test "mitmproxy console paints the Archway palette" {
  local config="$ARCHWAY_ROOT/dotfiles/dot_config/mitmproxy/config.yaml"
  local addon="$ARCHWAY_ROOT/dotfiles/dot_config/mitmproxy/addons/archway_theme.py"
  assert_file_contains "$config" 'console_palette: dark'
  assert_file_contains "$config" 'console_palette_transparent: true'
  assert_file_contains "$config" 'archway_theme.py'
  assert_file_contains "$addon" 'palettes.palettes["dark"]'
  assert_file_contains "$addon" 'theme.d/starship.toml'
  if ! python3 -c 'import mitmproxy' > /dev/null 2>&1; then
    skip 'mitmproxy is not installed'
  fi
  run python3 -c '
import importlib.util, sys, tomllib
from pathlib import Path
from mitmproxy.tools.console import palettes
spec = importlib.util.spec_from_file_location("archway_theme", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.load(None)
entries = palettes.palettes["dark"].palette(True)
assert len(entries) > 100
assert any(e[0] == "heading" and e[1].startswith("#") for e in entries)
print("palette ok")
' "$addon"
  assert_eq 0 "$status"
  assert_contains "$output" 'palette ok'
}

@test "tmux keeps the C-b prefix and ships an attach helper" {
  local conf="$ARCHWAY_ROOT/dotfiles/dot_config/tmux/tmux.conf"
  assert_file_contains "$conf" 'set -g prefix C-b'
  assert_file_contains "$conf" 'bind C-b send-prefix'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh" 'tmux new-session -A -s'
  if ! command -v tmux > /dev/null 2>&1; then
    skip 'tmux is not installed'
  fi
  local sock="awtmux-$$"
  tmux -L "$sock" -f "$conf" new-session -d -s t 'sleep 5'
  run tmux -L "$sock" show -g prefix
  assert_contains "$output" 'C-b'
  run tmux -L "$sock" list-keys -T prefix C-b
  assert_contains "$output" 'send-prefix'
  tmux -L "$sock" kill-server
}

@test "atuin opens in the reference compact layout" {
  local config="$ARCHWAY_ROOT/dotfiles/dot_config/atuin/config.toml"
  assert_file_contains "$config" 'style = "compact"'
  assert_file_contains "$config" 'show_tabs = true'
  assert_file_contains "$config" 'show_preview = true'
  assert_file_contains "$config" 'show_help = false'
  assert_file_contains "$config" 'max_preview_height = 4'
  # Follows the shell keymap, and Enter returns the command for editing
  # instead of running it.
  assert_file_contains "$config" 'keymap_mode = "auto"'
  assert_file_contains "$config" 'enter_accept = false'
  # Built-in token shapes and throwaway/loot directories never reach the db.
  assert_file_contains "$config" 'secrets_filter = true'
  assert_file_contains "$config" 'cwd_filter = ["^/tmp", "/loot/"]'
  assert_file_contains "$config" 'workspaces = true'
  assert_file_contains "$config" 'filter_mode = "global"'
  assert_file_contains "$config" 'search_mode = "fuzzy"'
}

@test "Tab completion uses fzf-tab when it is installed" {
  local tools_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/30-tools.zsh"
  run grep -qF 'fzf-tab-git/fzf-tab.zsh' "$tools_file"
  assert_eq 0 "$status"
  local completion_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/10-completion.zsh"
  run grep -qF "zstyle ':completion:*' menu no" "$completion_file"
  assert_eq 0 "$status"
  # compinit reuses the dump only when the file actually exists.
  run grep -qF 'compinit -C -d' "$completion_file"
  assert_eq 0 "$status"
  run grep -qF '[[ -f $_archway_compdump ]]' "$completion_file"
  assert_eq 0 "$status"
  # Three panes with the reference's labels, and previews for paths.
  run grep -qF -- "--input-label ' Search '" "$tools_file"
  assert_eq 0 "$status"
  run grep -qF -- "--list-label ' Results '" "$tools_file"
  assert_eq 0 "$status"
  run grep -qF -- "--preview-label ' Preview '" "$tools_file"
  assert_eq 0 "$status"
  # fzf-tab inherits the theme opts so its `>` prompt is the theme primary, the
  # same as Ctrl-T and Alt-C, and no counter/`<` marker is drawn.
  run grep -qF "use-fzf-default-opts yes" "$tools_file"
  assert_eq 0 "$status"
  run grep -qF -- "--prompt '> '" "$tools_file"
  assert_eq 0 "$status"
  # Description band under the search bar, text and border in the accent.
  run grep -qF -- 'header:#FF2E9F:bold,header-border:#FF2E9F' "$tools_file"
  assert_eq 0 "$status"
  run grep -qF -- '--header-first' "$tools_file"
  assert_eq 1 "$status"
  run grep -qF -- '--info=hidden' "$tools_file"
  assert_eq 0 "$status"

  run grep -qF "fzf-tab:complete:cd:*' fzf-preview" "$tools_file"
  assert_eq 0 "$status"
  # Every command gets a preview: `ls dir/`, `nvim dir/`, `vi`, `nano`.
  run grep -qF "zstyle ':fzf-tab:complete:*:*' fzf-preview" "$tools_file"
  assert_eq 0 "$status"
  run grep -qF 'eza --tree --level=2' "$tools_file"
  assert_eq 0 "$status"
  # atuin is initialised through the keymap finalizer after fzf, so Ctrl-R
  # keeps opening the history picker instead of fzf's history widget.
  local keymap_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/05-keymap.zsh"
  local fzf_line finalize_line atuin_line
  fzf_line=$(grep -nF 'source <(fzf --zsh)' "$tools_file" | cut -d: -f1)
  finalize_line=$(grep -nF '_archway_keymap_finalize' "$tools_file" | tail -1 | cut -d: -f1)
  atuin_line=$(grep -nF 'atuin init zsh' "$keymap_file" | head -1 | cut -d: -f1)
  [[ -n $fzf_line ]]
  [[ -n $finalize_line ]]
  [[ -n $atuin_line ]]
  ((finalize_line > fzf_line))
}

@test "tmux keeps the C-b prefix and 0-based window numbers" {
  local conf="$ARCHWAY_ROOT/dotfiles/dot_config/tmux/tmux.conf"
  assert_file_contains "$conf" 'set -g prefix C-b'
  assert_file_contains "$conf" 'set -g base-index 0'
  run grep -F 'prefix C-Space' "$conf"
  assert_eq 1 "$status"
  run grep -qF "bind % split-window -h" "$conf"
  assert_eq 0 "$status"
  run grep -qF "bind '\"' split-window" "$conf"
  assert_eq 0 "$status"
}

@test "zoxide does not alias over the zi function" {
  local tools="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/30-tools.zsh"
  local workflow="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  assert_file_contains "$tools" 'alias z=cd'
  run grep -qF 'alias zi' "$tools"
  assert_eq 1 "$status"
  assert_file_contains "$workflow" 'zi() {'
}

@test "interactive bat uses archway-preview's ordered gutter" {
  local tools="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/30-tools.zsh"
  assert_file_contains "$tools" 'ARCHWAY_PREVIEW_ALL=1 archway-preview'
  assert_file_contains "$tools" 'command bat "$@"'
}

@test "bat pages with mouse and touchpad scrolling" {
  local envfile="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/00-env.zsh"
  assert_file_contains "$envfile" 'BAT_PAGER='
  assert_file_contains "$envfile" '--mouse'
  assert_file_contains "$envfile" '--wheel-lines=3'
  # The pager keeps bat's colour and less's quit-on-one-screen behaviour.
  assert_file_contains "$envfile" 'less -R -F -X -i -M --mouse --wheel-lines=3'
}

@test "archway-preview shows git status and markers for changed files" {
  local repo="$SANDBOX/preview-repo"
  mkdir -p "$repo"
  git -C "$repo" init -q
  printf 'line1\n' > "$repo/mod.txt"
  git -C "$repo" -c user.email=t@t -c user.name=t add mod.txt
  git -C "$repo" -c user.email=t@t -c user.name=t commit -qm init
  printf 'line1\nline2\n' > "$repo/mod.txt"
  printf 'new\n' > "$repo/new.txt"

  local preview plain
  preview=$(env -u NO_COLOR "$ARCHWAY_ROOT/dotfiles/dot_local/bin/executable_archway-preview" "$repo/mod.txt")
  # The raw diff header is gone; the changed line is marked left of its number.
  [[ $preview != *'diff --git'* ]]
  # Green addition marker and a green status block.
  [[ $preview == *$'\033[42;30m'* ]]
  [[ $preview == *$'\033[32m+'* ]]
  preview=$(env -u NO_COLOR "$ARCHWAY_ROOT/dotfiles/dot_local/bin/executable_archway-preview" "$repo/new.txt")
  [[ $preview == *'+1'* ]]
  # Marker first, number and pipe share its colour, code starts reset.
  [[ $preview == *$'\033[32m+1 │\033[0m'* ]]
  # NO_COLOR strips the escape sequences and keeps the marker column.
  plain=$(env NO_COLOR=1 "$ARCHWAY_ROOT/dotfiles/dot_local/bin/executable_archway-preview" "$repo/mod.txt")
  [[ $plain != *'diff --git'* ]]
  [[ $plain == *'+2 │ line2'* ]]
  [[ $plain != *$'\033['* ]]
}

@test "kitty ships a beam cursor, no blinking, and reports long commands" {
  local conf="$ARCHWAY_ROOT/dotfiles/dot_config/kitty/kitty.conf"
  # The beam is the insert-mode shape; zsh switches to a block in vi command
  # mode. Blinking is off: a blinking cursor reads as a pending command.
  assert_file_contains "$conf" 'cursor_shape          beam'
  assert_file_contains "$conf" 'cursor_blink_interval 0'
  assert_file_contains "$conf" 'notify_on_cmd_finish unfocused 15'
}

@test "global gitignore covers local env and editor noise" {
  local ignore="$ARCHWAY_ROOT/dotfiles/dot_config/git/ignore"
  [[ -f $ignore ]] || fail 'global gitignore is missing'
  for pattern in '.env' '.venv/' '.direnv/' '*.swp'; do
    assert_file_contains "$ignore" "$pattern"
  done
  # A committed example file must stay visible, or onboarding breaks.
  assert_file_contains "$ignore" '!.env.example'
}

@test "eng scaffolds an engagement and refuses to overwrite one" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local workflow="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run zsh -n "$workflow"
  assert_eq 0 "$status"
  run env ARCHWAY_ENG_DIR="$SANDBOX/eng" zsh -f -c 'source "$1"; eng acme' _ "$workflow"
  assert_eq 0 "$status"
  for dir in recon scans loot notes; do
    [[ -d $SANDBOX/eng/acme/$dir ]] || fail "missing $dir"
  done
  [[ -f $SANDBOX/eng/acme/TARGET ]] || fail 'TARGET is missing'
  assert_file_contains "$SANDBOX/eng/acme/.envrc" "ENG_NAME='acme'"
  assert_file_contains "$SANDBOX/eng/acme/notes/log.md" '## Log'
  run env ARCHWAY_ENG_DIR="$SANDBOX/eng" zsh -f -c 'source "$1"; eng acme' _ "$workflow"
  assert_eq 1 "$status"
  assert_contains "$output" 'already exists'
}

@test "tp opens a tmux session per project" {
  local workflow="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run grep -qF 'tp() {' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'zoxide query -l' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'tmux switch-client -t' "$workflow"
  assert_eq 0 "$status"
}

@test "workflow helpers cover zoxide, project env and passwords" {
  local workflow="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run grep -qF 'zi() {' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'zoxide query -i' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'loadenv() {' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'chmod 600 it' "$workflow"
  assert_eq 0 "$status"
  run grep -qF 'passgen() {' "$workflow"
  assert_eq 0 "$status"
}

@test "carapace stays opt-in so fzf-tab lists path arguments" {
  local completion="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/10-completion.zsh"
  assert_file_contains "$completion" '${ARCHWAY_CARAPACE:-0}'
}

@test "the history module filters credentials and uses XDG state" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local history_file="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/35-history.zsh"
  run zsh -n "$history_file"
  assert_eq 0 "$status"
  run env XDG_STATE_HOME="$SANDBOX/state" zsh -f -c '
    source "$1"
    if _archway_private_command "export GITHUB_TOKEN=abc"; then print leaked; else print filtered; fi
    if _archway_private_command "curl -H Authorization: Bearer abc https://x"; then print leaked; else print filtered; fi
    if _archway_private_command "smbclient //10.0.0.5/share -U bob%Secret1"; then print leaked; else print filtered; fi
    if _archway_private_command "nxc smb 10.0.0.5 -u bob -p Secret1"; then print leaked; else print filtered; fi
    if _archway_private_command "ftp://bob:Secret1@example.com/file"; then print leaked; else print filtered; fi
    if _archway_private_command "git status"; then print kept; else print dropped; fi
    print -r -- "$HISTFILE"
  ' _ "$history_file"
  assert_eq 0 "$status"
  assert_contains "$output" "filtered"
  assert_contains "$output" "kept"
  assert_contains "$output" "$SANDBOX/state/zsh/history"
  if [[ $output == *"leaked"* ]]; then
    fail "a credential-bearing command reached history"
  fi
}

@test "pruning stale artifacts never removes a live dotfile" {
  local src="$SANDBOX/src"
  mkdir -p "$src/dot_config/zsh" "$HOME/.config/zsh"
  printf 'zshrc\n' > "$src/dot_config/zsh/dot_zshrc"
  printf 'user config\n' > "$HOME/.config/zsh/.zshrc"

  DOTFILES_SRC="$src"
  ensure_dirs "$STATE_DIR"
  printf '%s\t%s\t%s\n' "$HOME/.config/zsh/.zshrc" chezmoi "2026-01-01T00:00:00" > "$MANAGED_MANIFEST"

  run dotfiles_prune_stale
  assert_eq 0 "$status"
  [[ -f $HOME/.config/zsh/.zshrc ]] || fail "live dotfile was pruned"
}

@test "pruning removes a managed artifact that left the source" {
  local src="$SANDBOX/src"
  mkdir -p "$src/dot_config/hypr" "$HOME/.config/hypr"
  printf 'lua\n' > "$src/dot_config/hypr/hyprland.lua"
  printf 'old\n' > "$HOME/.config/hypr/hyprland.conf"

  DOTFILES_SRC="$src"
  ensure_dirs "$STATE_DIR"
  printf '%s\t%s\t%s\n' "$HOME/.config/hypr/hyprland.conf" chezmoi "2026-01-01T00:00:00" > "$MANAGED_MANIFEST"

  run dotfiles_prune_stale
  assert_eq 0 "$status"
  assert_missing "$HOME/.config/hypr/hyprland.conf"
  run grep -c hyprland.conf "$MANAGED_MANIFEST"
  assert_eq 1 "$status"
}

@test "pruning accepts a chezmoi source with an executable_ attribute" {
  # `executable_pre-commit` installs as `pre-commit`. The reverse mapping is the
  # base name, so pruning must also accept the attribute-prefixed source; a
  # plain existence check would delete a hook that is working.
  assert_eq "$ARCHWAY_ROOT/dotfiles/dot_config/git/hooks/pre-commit" \
    "$(dotfiles_target_source "$HOME/.config/git/hooks/pre-commit")"
  run dotfiles_source_exists "$ARCHWAY_ROOT/dotfiles/dot_config/git/hooks/pre-commit"
  assert_eq 0 "$status"
  run dotfiles_source_exists "$ARCHWAY_ROOT/dotfiles/dot_config/git/hooks/removed-hook"
  assert_eq 1 "$status"
}

@test "GTK file chooser keeps a visible confirm button and a dark base" {
  local theme="$ARCHWAY_ROOT/themes/_shared/gtk/gtk.css"
  assert_file_contains "$theme" "headerbar button.titlebutton"
  assert_file_contains "$theme" "headerbar button:not(.titlebutton)"
  assert_file_contains "$theme" "button.suggested-action"
  assert_file_contains "$theme" "filechooser .dialog-action-area button"
  # Portal/Thunar processes get the same neutral base as the session.
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/environment.d/10-archway-gtk.conf" "GTK_THEME=Adwaita:dark"
}

@test "git signs commits and routes every repository through one hook dir" {
  local cfg="$ARCHWAY_ROOT/dotfiles/dot_config/git/config"
  assert_file_contains "$cfg" "hooksPath = ~/.config/git/hooks"
  assert_file_contains "$cfg" "gpgsign = true"
  assert_file_contains "$cfg" "format = ssh"
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/git/hooks/executable_pre-commit" \
    "gitleaks protect --staged"
}

@test "direnv refuses a half-loaded project environment" {
  local cfg="$ARCHWAY_ROOT/dotfiles/dot_config/direnv/direnv.toml"
  assert_file_contains "$cfg" "strict_env = true"
  assert_file_contains "$cfg" "disable_stdin = true"
}

@test "toolchain defaults are pinned in the files the tools actually read" {
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_cargo/config.toml" "mold"
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_cargo/config.toml" "sccache"
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_npmrc" "engine-strict=true"
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/ruff/ruff.toml" '"S"'
  assert_file_contains "$ARCHWAY_ROOT/dotfiles/dot_config/uv/uv.toml" 'link-mode = "clone"'
}

@test "security helpers archive scans and never open a listener" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local helpers="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/45-security.zsh"
  run zsh -n "$helpers"
  assert_eq 0 "$status"
  assert_file_contains "$helpers" '-oA'
  assert_file_contains "$helpers" '-of json'
  assert_file_contains "$helpers" 'bubblewrap is required'
  run grep -n '0\.0\.0\.0' "$helpers"
  assert_eq 1 "$status"
  run grep -n 'sudo' "$helpers"
  assert_eq 1 "$status"
}

@test "eng scaffolds scans, evidence and a report skeleton" {
  command -v zsh > /dev/null || skip "zsh is not installed in this environment"
  local wf="$ARCHWAY_ROOT/dotfiles/dot_config/zsh/conf.d/40-workflow.zsh"
  run zsh -f -c 'source "$1"; ARCHWAY_ENG_DIR="$2"; eng acme' _ "$wf" "$SANDBOX/engs"
  assert_eq 0 "$status"
  local d
  for d in recon scans loot notes evidence; do
    [[ -d $SANDBOX/engs/acme/$d ]] || fail "missing directory: $d"
  done
  assert_file_contains "$SANDBOX/engs/acme/.envrc" 'use mise'
  assert_file_contains "$SANDBOX/engs/acme/.envrc" 'WORDLISTS'
  assert_file_contains "$SANDBOX/engs/acme/report.md" '## Findings'
  assert_file_contains "$SANDBOX/engs/acme/notes/log.md" '## Log'
}
