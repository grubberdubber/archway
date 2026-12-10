# Thunar

Thunar is the GUI file manager (`Super+E`); `Super+Alt+E` opens yazi in a
floating terminal. It is configured as a keyboard-first details view: ISO dates,
folders first, no image-preview pane, no client-side decorations, and a window
that fits the reference 1366x768 screen.

## One source of truth

Thunar 4.18+ keeps its state in the **xfconf channel**
`~/.config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml`. That file is the only
place settings live:

`dotfiles/dot_config/xfce4/xfconf/xfce-perchannel-xml/thunar.xml`

An older `dotfiles/dot_config/Thunar/thunar.xml` used to ship a second copy with
different values (thumbnails `ALWAYS` vs `LOCAL_ONLY`, location bar entry vs
buttons, two different window sizes). Thunar never read it; it only created
drift, so it was removed. The context-menu actions still live in
`dotfiles/dot_config/Thunar/uca.xml`.

## What is tuned, and why

| Key | Value | Reason |
|---|---|---|
| view | details, folders first, ISO dates | files are read, not browsed by icon |
| `last-side-pane` | tree | arrow keys walk the whole hierarchy, so you reach a Desktop folder without typing a path; `Ctrl+E` toggles the pane and the View menu switches to Shortcuts |
| `last-separator-position` | 180 | deep folder names stay readable and the separator is draggable |
| `last-sort-column` | name | a predictable order, folders first |
| `last-window-width/height` | 1080x640 | 1180x720 plus the WM border overflowed a 768p screen |
| `misc-use-csd` | `false` | Hyprland draws the border; a GTK headerbar ignored the palette and left a light strip |
| `misc-thumbnail-mode` | `LOCAL_ONLY` | `ALWAYS` repaints the list while thumbnails arrive (the flicker) and runs tumbler on network mounts |
| `misc-thumbnail-draw-frames` | `false` | one less box per row on a dense list |
| `last-image-preview-visible` | `false` | the preview column costs filenames; `Space` still previews |
| `misc-always-show-tabs` | `true` | `Ctrl+T` and `Ctrl+Page_Up/Down` get a visible target |
| `misc-single-click` | `false` | a trackpad tap should select, not open |

## Recent files

Thunar ships a `Recent` location (`recent:///`) fed by the GTK recent manager:
Open, Save and download dialogs register their files there, and it is the
fastest way back to the folder you were working in this morning. `Super+R`
opens it directly; inside Thunar it is also in the Go menu, and the *Shortcuts*
side pane lists it alongside Desktop, Downloads and Documents when you switch
the pane with the View menu.

## Colours

GTK apps start from a neutral dark base and are recoloured by the generated
`~/.config/gtk-3.0/archway.css` (imported from `gtk-3.0/gtk.css`). The session
sets `GTK_THEME=Adwaita:dark` in `hyprland.lua`; without it Thunar loaded
whatever GTK theme the user had installed and the widgets the stylesheet does
not cover kept a foreign palette, which is what produced the mismatched toolbar
and light strips. File choosers opened from a browser go through
`xdg-desktop-portal-gtk`, which reads the same settings, so they match.

## Custom actions

| Action | Applies to | What it runs |
|---|---|---|
| Open Terminal Here (`Ctrl+Alt+T`) | folder | `kitty --working-directory <dir>` |
| Open in Yazi (`Ctrl+Alt+Y`) | folder or file | `yazi` in a floating kitty window |
| Edit with Neovim (`Ctrl+Alt+N`) | file | `nvim <file>` |
| Copy Path (`Ctrl+Shift+C`) | folder or file | absolute path to the Wayland clipboard |
| Copy Relative Path | folder or file | path relative to the folder, for code and commands |
| Open in New Tab | folder | `thunar <dir>`, which opens a tab in the current window |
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

The four most used actions have accelerators, so they never need the context
menu: `Ctrl+Alt+T` terminal, `Ctrl+Alt+Y` yazi, `Ctrl+Alt+N` Neovim and
`Ctrl+Shift+C` copy path. The rest are one `Menu`/`Shift+F10` away.

Thunar's own shortcuts are unchanged: `Ctrl+L` for a path, `Ctrl+F` to search,
`Ctrl+T` for a tab, `Ctrl+Page_Up/Page_Down` between tabs, `Space` for a quick
preview, and type-ahead to select by name. The context menu opens with the
`Menu` key or `Shift+F10`, so the actions above are reachable without a mouse.
