# Thunar

Thunar is configured as a keyboard-first file manager: details view, ISO dates,
folders first, no image-preview pane, no client-side decorations (the window
manager draws the border), and the actions below in the context menu.

Settings live in `dotfiles/dot_config/Thunar/thunar.xml`; the context-menu
actions live in `dotfiles/dot_config/Thunar/uca.xml`. Both are installed by
`chezmoi`, so a new machine gets the same behaviour without clicking through
preferences.

## Custom actions

| Action | Applies to | What it runs |
|---|---|---|
| Open Terminal Here | folder | `kitty --working-directory <dir>` |
| Open in Yazi | folder or file | `yazi` in a floating kitty window |
| Edit with Neovim | file | `nvim <file>` |
| Copy Path | folder or file | absolute path to the Wayland clipboard |
| Copy Name | folder or file | basename to the clipboard |
| Git Status Here | folder | `lazygit` in the folder |
| Git Log Here | folder | `git log --oneline --graph --decorate -40` |
| SHA-256 | file | `sha256sum` |
| Inspect Metadata | file | `exiftool` |
| Hex Preview | file | `xxd` |
| Strings | file | `strings -n 6` |
| Binwalk | file | `binwalk` |
| Extract Here | archive | `bsdtar -xf` in the containing folder |
| View Image / Play with mpv / Read in zathura | file | `imv`, `mpv`, `zathura` |

All of them are read-only except **Extract Here**, which writes the archive
contents next to the archive itself. Nothing runs as root, nothing deletes
files, and every path is quoted, so names with spaces or quotes are safe.

Dependencies are ordinary packages; an action is inert if its binary is missing.
`lazygit`, `yazi`, `exiftool`, `binwalk`, `xxd`, `strings` and `bsdtar` come from
the `developer`/`doctor` manifests.

## Keyboard

Thunar's own shortcuts are unchanged: `Ctrl+L` for a path, `Ctrl+F` to search,
`Ctrl+T` for a tab, `Ctrl+Page_Up/Page_Down` between tabs, `Space` for a quick
preview, and type-ahead to select by name. The context menu opens with the
`Menu` key or `Shift+F10`, so the actions above are reachable without a mouse.
