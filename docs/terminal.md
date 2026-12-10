# Terminal workflow helpers

`~/.config/zsh/conf.d/40-workflow.zsh` adds small, dependency-guarded helpers.
They are conveniences, not wrappers that hide the real tool: every one either
prints what it runs or runs a single standard command. Nothing performs
offensive automation, and no helper talks to the network unless its name says
so (`status`, `headers`, `cert`).

| Helper | What it does |
|---|---|
| `croot` | `cd` to the root of the current git repository |
| `fcd` | pick a directory with `fd` + `fzf` and `cd` into it |
| `zi` | pick a directory from zoxide's frecency database and `cd` into it |
| `loadenv [file]` | export a project `.env` (default `.env`) and warn if it is group/world readable |
| `passgen [len]` | random password from the kernel CSPRNG (`openssl`), 24 chars by default |
| `dns <name>` | A, AAAA and MX records (`dig`, else `resolvectl`) |
| `venv [dir]` | create and activate a project-local Python virtualenv (direnv loads `.envrc` automatically) |
| `serve [port] [dir]` | HTTP server on `127.0.0.1`, never on `0.0.0.0` |
| `killport <port>` | kill the process listening on a TCP port (`lsof`, else `fuser`) |
| `fkill` | pick a process with `fzf`, then `SIGTERM` it |
| `status <url>` | HTTP code, total time and size in one line |
| `headers <url>` | response headers, following redirects |
| `cert <host-or-url>` | TLS subject, issuer and validity dates |
| `json [file]` | colourised `jq`, falling back to `python -m json.tool` |
| `sha [files…]` | SHA-256 of files or stdin |
| `b64e` / `b64d` | base64 encode stdin on one line / decode |
| `urlenc` / `urldec` | percent-encode or decode a line (payloads, query strings) |
| `jwt [token]` | decode a JWT header and payload locally; never verifies |
| `now` / `epoch` | ISO-8601 timestamp / unix epoch for notes and logs |
| `extract <archive>` | unpack by extension: tar.{gz,xz,zst,bz2}, zip, 7z, rar, gz, xz, zst |
| `eng <name>` | scaffold an authorised engagement: `recon/ scans/ loot/ notes/`, `TARGET`, `.envrc`, notes log (mode 700) |
| `tp` | pick a project from zoxide and open or switch to its tmux session |
| `gitmaint` | `git maintenance start` once per user (gc, commit-graph, prefetch) |

## tmux

Start or attach with `tm` (session `main`, or `tm work`). `C-b` is the prefix,
so it only does something **inside** a tmux session: press `tm` first, then
`C-b c` for a new window, `C-b %` / `C-b "` to split. Outside tmux a bare `C-b`
is just the shell's `backward-char` key.

The prefix is the default `C-b` and windows are numbered from `0`, so the
stock shortcuts work without relearning anything:

| Keys | Action |
|---|---|
| `C-b c` | new window (in the current directory) |
| `C-b n` / `C-b p` | next / previous window |
| `C-b 0..9` | jump to that window |
| `C-b ,` | rename the window |
| `C-b %` / `C-b "` | split left-right / top-bottom |
| `C-b` + arrows or `o` | move focus between panes |
| `C-b x` | close the pane (asks to confirm) |
| `C-b z` | zoom / unzoom the pane |
| `C-b d` | detach, leaving the session running |
| `C-b [` | copy mode (`q` exits, `Space` marks, `Enter` copies) |
| `C-b ?` | list every bound key |
| `C-b C-b` | send a literal `C-b` to the pane |

No tmux binding grabs a key the shell needs: the prefix is consumed by tmux
before the line editor sees it. Outside tmux, `C-b` stays the line editor's
`backward-char` (one character to the left), which is why it seems to "do
nothing" when no session is running.

## Editing mode and keys

`conf.d/05-keymap.zsh` enables **vi mode** by default: Esc, `h/j/k/l`, `w/b/e`,
`dw`, `cw`, `ciw`, `0`/`$`, `x`, `p`, `r`, `A`, `I`, `u` to undo, `v` for
visual mode and `H`/`L` for history. Editing the line in `$EDITOR` is
`Ctrl+X Ctrl+E` (also bound in emacs mode); `v` is left to visual mode. The
prompt marker is the double chevron from the reference prompt, recoloured:
`❯❯` green while inserting, yellow in command mode, red after a failure. A
literal `>>` was tried and dropped, because it reads as shell append
redirection.

The **terminal cursor follows the mode**, which is the visual signal that says
where you are: a thin beam while inserting and a solid block in command mode.
Without it, typing a command in normal mode is easy to miss until it runs.
kitty ships with `cursor_shape beam` and no blinking, and `zsh` emits the
DECSCUSR sequence on every mode change; terminals that do not support it are
skipped.

The mode lives in the prompt symbol on purpose. An earlier version also painted
a `-- NORMAL --` line in the message area, but repainting it on every Esc/i ate
the output above the prompt when the keys were pressed repeatedly, so it was
removed.

Backspace deletes backwards in both modes. zsh binds it to `vi-backward-char`
in command mode, which only moves the cursor; Archway rebinds `^?` and `^H` to
`backward-delete-char` so Esc, then Backspace, actually erases.

zsh's vi insert mode leaves the usual terminal shortcuts unbound, so Archway
restores them in insert and emacs modes (command mode keeps vim semantics):

| Key | Action |
|---|---|
| Ctrl+A / Ctrl+E | beginning / end of line |
| Ctrl+K | kill to end of line |
| Ctrl+U | kill to beginning of line |
| Ctrl+Y | yank |
| Ctrl+L | clear screen |
| Ctrl+W | delete previous word |

The prompt is flat on purpose: every module paints only a foreground colour,
with no filled segment blocks, so it works over a transparent terminal or a
wallpaper. The working directory is red, the git icon keeps the purple of the
reference prompt, the branch name stays yellow, dirty markers (`!?`) are
orange and command duration is cyan. The chevrons follow the last visible
segment with a single space instead of a floating gap.

```sh
keymap                  # print the active mode
keymap emacs            # readline-style for this session only
keymap vi               # back to vi for this session
keymap save emacs       # make emacs the default for new shells
keymap reset            # remove the saved choice; vi is the default again
```

`keymap vi|emacs` is deliberately session-only: a test or a single command can
switch modes without silently changing every future shell. `ARCHWAY_ZSH_KEYMAP=emacs zsh`
does the same for one process. A saved preference lives in
`~/.config/archway/zsh-keymap`; an unknown value falls back to vi, never to
emacs. In emacs mode `KEYTIMEOUT` returns to 40 (0.4 s) so `Esc` still works as
the Meta prefix; vi mode uses 10 (0.1 s), which keeps `Esc` instant while
leaving room for the second key of `dw`, `ciw`, `d$` or `Ctrl+X Ctrl+R` (1 ms
timed every multi-key command out).

Ctrl+R opens atuin's compact picker with the reference layout: `Search │ Inspect`
tabs, `GLOBAL` filter, duration and relative time per command, and a short
preview of the highlighted entry. Settings live in `~/.config/atuin/config.toml`
(`style`, `inline_height`, `show_tabs`, `show_preview`, `max_preview_height`).
`keymap_mode = "auto"` follows the shell: Ctrl+R from insert starts in
`vim-insert`, so typing goes straight into the search bar and `Esc` switches to
list navigation with `j`/`k`; Ctrl+R from vi command mode starts in
`vim-normal`. `enter_accept = false` returns the chosen command to the prompt
instead of executing it, so an accidental Enter never runs a half-typed line.

Two more filters keep the database clean: `secrets_filter` (on by default)
refuses known token shapes (AWS, GitHub, GitLab, Slack, Stripe, npm, Pulumi…),
and `cwd_filter` drops everything run from `/tmp` and from any engagement's
`loot/`. `workspaces = true` adds the repository-root filter to the Ctrl+R
cycle, so within a project you can search only that project's commands. Atuin is initialised with
`--disable-ai`: its default `?` binding swallowed a literal question mark in
insert mode. Ctrl+R opens the same picker from every mode; after `Esc` it opens
in normal list navigation (`j`/`k`), so it feels like vim instead of fzf's
history widget. Command mode keeps vim's `/` history search, and redo stays on
`Ctrl+X Ctrl+R` because `Ctrl+R` now belongs to Atuin.

## Font zoom

`Ctrl+Shift+=` and `Ctrl+Shift+-` resize the font in whole points, so the face
stays identical (JetBrains Mono at 11.0) instead of drifting into fractional
sizes where hinting makes it look like another font. `Ctrl+Shift+0` resets to
the configured size; the default surface is unchanged.

## Aliases and commands

The shell never hides what a command does. `rm`, `cp`, `mv` and `cat` are the
real binaries, and `rg` keeps its defaults (respects `.gitignore`, skips hidden
files); `rgf` is the explicit opt-in for hidden files. `du`, `df` and `top` are
not swapped for other tools behind your back.

| Alias | Expands to |
|---|---|
| `ls` | `eza --icons --group-directories-first` (no `-a`) |
| `ll` | `eza -la --icons --group-directories-first --git` |
| `la` | `eza -a --icons --group-directories-first` |
| `l` | `eza -l --icons --group-directories-first --git` |
| `lt` | `eza --tree --level=2 --icons` |
| `catn` | `bat --style=plain --paging=never --plain` |
| `v`, `vim` | `nvim` |
| `g`, `gs`, `gd`, `gds`, `gl` | short git status/diff/log commands |

Completion is driven by `fzf-tab`: `zstyle ':completion:*' menu no` keeps zsh's
own menu from drawing behind the picker, and `compinit` reuses its dump only
when the file actually exists.

Every preview (Ctrl+T, Alt+C and Tab) uses `~/.local/bin/archway-preview`: a
directory opens as an `eza` tree and a file shows its git changes first — yellow
status, green added lines, red removed lines — followed by its content. Outside
a repository, or for an unchanged file, it is just the `bat` preview.

Ctrl+T opens the file picker and inserts the selected path(s) into the command
line (`tab` marks several, `ctrl-/` toggles the preview, `ctrl-d`/`ctrl-u`
scroll it by half a page); Alt+C does the same for directories and runs `cd`.
`fd --strip-cwd-prefix` keeps the inserted path relative (`src/main.c`, not
`./src/main.c`), and Ctrl+T lists directories too, so `cp`, `du` or `nvim` can
take a folder directly.

Both pickers wear the **same interface as `fzf-tab`**: a blue `Search` pane on
top, a green list section, a magenta preview section, a green pointer and
selection, blue info and a yellow marker. The panes come from `--style=full`,
so Ctrl+T and Tab completion read as one tool instead of two different pickers.
Two details keep it identical to Tab completion: `--layout=reverse` (without it
`--style=full` puts the `Search` pane and the list at the bottom of the window)
and `--gutter ' '` (without it fzf fills the left column with `▌` bars). The
outer grey frame is off (`--border=none`). Under the search bar sits one title
band, `files and directories` for Ctrl+T and `directories` for Alt+C, with its
text and border in `#FF2E9F`; fzf-tab draws the same band from the completion
description. The search prompt is `>` plus a space in the theme primary, and
`--info=hidden` keeps the counter and the `<` "still loading" marker out of the
bar while `fd` streams the list; the same two flags go to `fzf-tab` together
with `use-fzf-default-opts yes`, so all three pickers share the palette. Alt+C maps `Tab`/`Shift-Tab` to down/up;
Ctrl+T uses `tab:toggle+down` and
`btab:up+toggle`, so Shift-Tab goes back and unmarks the line instead of marking
the next one. Both use the theme's palette with `Files` /
`Directories` and `Preview` labels, and previews come from `bat` (files) and
`eza` (directories).

Tab completion opens in an `fzf` picker when `fzf-tab` is installed (AUR
`fzf-tab-git`, already in `packages/aur-core.txt`). It runs with the reference
rice's layout: three panes labelled `Search`, `Results` and `Preview` with
coloured borders, a `>` pointer, `space` to accept and previews of directories
(`eza`) and files (`bat`). Without the plugin, Tab keeps zsh's built-in
completion menu.

The arrow keys behave the same in both modes and in both keymaps:

| Key | Action |
|---|---|
| Up / Down | history search by the text already typed |
| Left / Right | move one character |
| Ctrl+Left / Ctrl+Right | move one word |
| Home / End | beginning / end of line |
| Ctrl+R | atuin fuzzy history (falls back to `history-incremental-search-backward`) |

## History and transcripts

History lives in `~/.local/state/zsh/history` for both zsh and atuin. A
`zshaddhistory` hook drops commands that carry credentials (`Authorization:`,
`--password`, `--token`, `export *_TOKEN=`, private-key headers) before they
reach disk; atuin applies the same patterns. This is a safety net, not a
substitute for a password manager.

`rec` starts a timestamped transcript under
`~/.local/state/archway/sessions/` in a nested login shell, and `rec-ls` lists
the recordings. Use it for audits, lab work or a debugging session you may need
to replay. `eng <name>` creates the engagement tree under
`~/.local/share/engagements/<name>` and ends by printing the `rec` command, so
every command of the session lands in `notes/log.md`-adjacent evidence instead
of being lost in scrollback.

```sh
eng acme            # recon/ scans/ loot/ notes/, TARGET, .envrc (mode 700)
cd ~/.local/share/engagements/acme && direnv allow
rec                 # transcript of the session
```

## Cursors

**Terminal**: beam in insert, block in command mode (above). Replace/visual
modes keep the block, which is what vim does.

**Mouse**: `Qogirr-Dark`, the reference rice's cursor. Hyprland exports
`XCURSOR_THEME=Qogirr-Dark` with size 24, and GTK/Qt apps read the same name
from `~/.config/gtk-3.0/settings.ini` (`gtk-cursor-theme-name`). Archway does
not ship someone else's cursor artwork: install the theme and Archway points
the compositor at it. The reference repo bundles it as
`gh0stzk-cursor-qogirr` (not in the AUR at the time of writing); the plain
Qogir cursors from `qogir-icon-theme` are the upstream source.

Apply it to a running session without logging out:

```sh
hyprctl setcursor Qogirr-Dark 24
```

If the theme is missing, Hyprland falls back to its default cursor and nothing
breaks; only the look changes.

## Git

`~/.config/git/ignore` is a global ignore for local noise only: `.env` and its
variants (but `!.env.example` stays visible), `.venv/`, `.direnv/`, editor swap
files and OS droppings. Anything a collaborator must also ignore belongs in the
project's own `.gitignore`; this file is invisible to them. Run `gitmaint` once
per machine to let git keep the repositories it knows about packed and
prefetched in the background.

```sh
rec                 # start; type exit or Ctrl-D to stop
rec-ls              # list recordings
```

## Prompt indicators

Beyond the directory and git state, the prompt shows only context that changes
a decision: the exit code of a failed command, `user@host` for root or SSH, the
container name, the active virtualenv, and the `tun0`/`wg0` address when a lab
VPN is up. Everything else stays out of the way.

## Examples

```sh
# A quick local endpoint while testing an API client
serve 8080 ./public

# Which process owns 3000, and kill it
killport 3000

# Inspect a redirect chain and TLS expiry before trusting an endpoint
headers https://example.com
cert example.com

# Decode a token captured in an authorised assessment
jwt "$TOKEN"

# Check an artefact you downloaded
sha archway-v0.1.0.tar.gz
```

## Security notes

- `serve` binds to loopback; expose it deliberately with a tunnel if you need
  remote access.
- `jwt` only decodes; it does not check signatures, so never treat its output as
  proof that a token is valid.
- These helpers do not install tools. If a dependency is missing, the helper
  says so and exits non-zero instead of failing halfway.
