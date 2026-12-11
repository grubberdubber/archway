# Yazi

Yazi is the TUI file manager (`Super+Alt+E`, or `y` from a shell). It is fast,
previews images and documents in the terminal, and keeps the keyboard as the
only input you need.

## Code highlighting

Yazi ships `syntect_theme = ""`, which falls back to its built-in **ANSI**
theme: code is coloured with the terminal palette, not with a hard-coded tmTheme.
Archway uses the same theme for `bat` (`themes/_shared/bat/archway.tmTheme` is
that scope map, with one deliberate exception) and for `delta`
(`syntax-theme = archway`). `keyword` and `storage` — `def`, `if`, `return`,
`fn`, `let` — use `#B388FF` instead of ANSI magenta, which is too dim on the
dark background. One palette switch still repaints the Yazi preview, `bat`,
`delta`, `fzf` previews and `archway-preview` together.

## What Archway manages, and what it does not

- **Theme:** `~/.config/yazi/theme.toml` is generated from the active
  `palette.toml` by `archway theme set`, so Yazi follows the same colours as the
  rest of the desktop.
- **Everything else is yours:** `yazi.toml`, `keymap.toml`, `init.lua`,
  `package.toml` and `plugins/` are not written by Archway. Yazi users tune
  those heavily (plugins, openers, previews) and an installer that replaced
  them would throw that work away.

## `y`: leave the shell where you stopped browsing

Plain `yazi` always returns you to the directory you started in, so the
navigation is lost. `y` wraps it:

```sh
y            # open yazi here
y ~/Downloads # open a specific folder
```

On exit, the wrapper reads Yazi's `--cwd-file` and `cd`s to the last visited
directory. `Q` inside Yazi quits *without* writing that file, which is the
escape hatch when you want to stay where you were.

## Keys worth memorising

| Key | Action |
|---|---|
| `h` / `l` | leave to the parent / enter the folder |
| `H` / `L` | back / forward through the history |
| `j` / `k` | next / previous entry |
| `Space` | toggle selection and move down (multi-file operations) |
| `v` | visual selection mode |
| `y` / `x` / `p` | yank (copy) / cut / paste |
| `o` / `O` | open / open with (chooser) |
| `q` / `Q` | quit / quit without handing the directory back |
| `K` / `J` | scroll the preview |

`d` deletes to the trash rather than unlinking, and `a` creates a file or
folder, so the destructive paths are the ones Yazi itself makes recoverable.

## Openers

Yazi's openers come from `yazi.toml`, which Archway leaves untouched, so the
editor is whatever `$EDITOR` points to — `nvim` in this setup, set in
`00-env.zsh` — and images open through the terminal's own protocol rather than
a separate viewer.
