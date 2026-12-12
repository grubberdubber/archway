-- SPDX-License-Identifier: GPL-3.0-or-later
-- Archway Hyprland session. Managed by chezmoi — local edits are reported by
-- `archway update` instead of being overwritten silently.
--
-- Hyprland 0.57 replaced hyprlang with a Lua configuration API (hl.*), so this
-- file is Lua, not key=value. Two generated pieces are loaded when present:
--   ~/.config/archway/theme.d/hyprland.lua   colours, gaps, rounding, opacity
--   ~/.config/hypr/conf.d/20-keybinds.lua    binds from keybinds/keybinds.toml
-- Session entry: start Hyprland through uwsm (ADR-013) so the compositor and
-- its components get a clean systemd lifecycle. Nothing here changes the
-- display manager or the user's default session.

local home = os.getenv("HOME") or error("HOME is not set")
local config_dir = home .. "/.config/hypr"

-- Missing generated files are not fatal: a fresh checkout must still parse.
local function source(path)
  local handle = io.open(path, "r")
  if not handle then
    return false
  end
  handle:close()
  dofile(path)
  return true
end

source(home .. "/.config/archway/theme.d/hyprland.lua")
source(config_dir .. "/conf.d/20-keybinds.lua")

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- Mouse cursor: the reference rice's Qogirr-Dark. It is an Xcursor theme, so
-- XCURSOR_THEME is the variable that matters; HYPRCURSOR_THEME is left unset
-- so Hyprland does not look for a hyprcursor manifest that does not exist.
-- The theme itself is user-provided (see docs/terminal.md#cursors); Archway
-- sets the choice instead of shipping someone else's cursor artwork.
hl.env("XCURSOR_THEME", "Qogirr-Dark")
-- GTK apps (Thunar, file choosers opened from a browser, portals) start from a
-- neutral dark theme and are recoloured by gtk-3.0/archway.css. Without this
-- they load whatever GTK theme the user happened to install and the widgets
-- the stylesheet does not cover keep a foreign palette — the mismatched
-- toolbar and light strips Thunar showed before. `Adwaita:dark` ships with GTK
-- itself, so it is always present.
hl.env("GTK_THEME", "Adwaita:dark")

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.config({
  input = {
    kb_layout = "us",
    kb_options = "compose:ralt",
    follow_mouse = 1,
    sensitivity = 0,
    -- Touchpad and mouse are configured separately on purpose: natural scroll
    -- is correct on a trackpad and wrong on a wheel. `input.touchpad` only
    -- affects trackpads, so the mouse keeps the traditional direction.
    touchpad = {
      natural_scroll = true,
      tap_to_click = true,
      -- Standard tap map: one finger left, two right, three middle. Do not
      -- enable clickfinger_behavior here: it counts fingers for physical
      -- presses instead of using the button areas, and on clickpads that also
      -- have real buttons (ThinkPad-style) a one-finger press on the right
      -- button is reported as a left click.
      tap_button_map = "lrm",
      disable_while_typing = true,
      scroll_factor = 1.0,
    },
  },
  general = {
    layout = "dwindle",
    allow_tearing = false,
    resize_on_border = true,
    snap = { enabled = true },
  },
  dwindle = {
    preserve_split = true,
    smart_split = true,
  },
  master = {
    new_status = "master",
  },
  -- Animations off by default: this desktop targets laptops and old GPUs, and
  -- the budget in AGENTS.md §2.7 is about latency, not eye candy. Set
  -- `animations = { enabled = true }` here if you prefer the movement.
  animations = {
    enabled = false,
  },
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    force_default_wallpaper = 0,
    focus_on_activate = true,
    mouse_move_enables_dpms = true,
  },
  debug = {
    -- Variable refresh rate: less work per frame on a battery-powered laptop.
    vfr = true,
  },
  -- XWayland stays enabled for legacy X11 clients (documented, not hidden).
  xwayland = {
    force_zero_scaling = false,
  },
})

-- Mice keep the classic scroll direction even when they identify oddly.
hl.device({ name = ".*[Mm]ouse.*", natural_scroll = false })

-- Three-finger horizontal swipe switches workspaces (no compositor animation).
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Every window is square. The theme still carries a corner radius for cards
-- inside apps (rofi, swaync, the bar pills), but a compositor-rounded window
-- arcs the border over the first cells of the content, which reads as a frame
-- inside terminals, editors and browsers alike.
hl.window_rule({
  name = "square-windows",
  match = { class = ".*" },
  rounding = 0,
})

-- Some toolkits (kitty included) ask to be maximized on map; tiling is the
-- whole point of this desktop, so the request is dropped instead of honoured.
hl.window_rule({
  name = "suppress-maximize-events",
  match = { class = ".*" },
  suppress_event = "maximize",
})

-- Floating windows are translucent: an overlay opened with Super+Shift+F and
-- the scratchpads let the layout behind show through. Dialogs and file pickers
-- opt back out below: text over a webpage is unreadable, and a picker whose
-- background is transparent looks broken. Text stays fully opaque; only the
-- surface fades. The rule is dynamic, so it also applies when a tiled window is
-- floated.
hl.window_rule({
  name = "floating-translucent",
  match = { float = true },
  opacity = "0.93 0.90",
})

-- Floating scratchpad and dialogs. `floating-term` is what Super+Shift+Return,
-- yazi and the cheatsheet launch, so a single rule keeps them consistent.
hl.window_rule({
  name = "floating-term",
  match = { class = "^(floating-term)$" },
  float = true,
  center = true,
  -- Wide enough for a real command, still leaves the wallpaper as context.
  size = "85% 72%",
})
-- Terminals are square. A rounded corner arcs the compositor border over the
-- first cells of the grid; with a full-bleed background that reads as a phantom
-- frame inside the window, most obvious around Neovim.
hl.window_rule({
  name = "terminal-square",
  match = { class = "^(kitty|floating-term|Alacritty|Foot|foot)$" },
  rounding = 0,
})

-- Firefox paints its own square surface edge to edge, so the compositor
-- rounding only shaved the corners into arcs that do not match the content.
hl.window_rule({
  name = "firefox-square",
  match = { class = "^(firefox|firefox-esr|librewolf|LibreWolf)$" },
  rounding = 0,
})

-- Scratchpads: a terminal and the notes editor live on their own special
-- workspaces. The rule places them there so `togglespecialworkspace` (bound to a
-- chord) can show and hide them without touching the tiling layout.
hl.window_rule({
  name = "scratchpad-term",
  match = { class = "^(scratch-term)$" },
  workspace = "special:term",
  float = true,
  size = "70% 60%",
})

hl.window_rule({
  name = "scratchpad-notes",
  match = { class = "^(scratch-notes)$" },
  workspace = "special:notes",
  float = true,
  size = "75% 70%",
})

hl.window_rule({ name = "pavucontrol", match = { class = "^(pavucontrol)$" }, float = true })
hl.window_rule({ name = "nm-connection-editor", match = { class = "^(nm-connection-editor)$" }, float = true })
hl.window_rule({ name = "blueman-manager", match = { class = "^(blueman-manager)$" }, float = true })

-- File choosers opened through the portal (Flatpak apps, and any GTK app that
-- sets GTK_USE_PORTAL) are their own top-level window. Tiled, they land in a
-- half-screen tile and can open behind the caller; the dialog is alive but
-- unfocused, so no shortcut and no Ctrl+click seems to work. Floating, centred
-- and unfocused-free is what the GTK picker expects.
hl.window_rule({
  name = "portal-file-chooser",
  match = { class = "^(xdg-desktop-portal-gtk|xdg-desktop-portal-gnome)$" },
  float = true,
  center = true,
  size = "72% 78%",
  opacity = "1.0 1.0",
})

-- Firefox/Chromium draw their own GTK picker in-process, so it carries the
-- browser class and never matched the portal rule: it opened tiled (or floated
-- at its requested size), inherited `floating-translucent`, and the page behind
-- showed through the file list. The dialog title is the stable part across
-- browsers, so match it exactly; a page that happens to be titled "Open File"
-- is rare enough not to float the main window.
hl.window_rule({
  name = "browser-file-chooser",
  match = {
    class = "^(firefox|firefox-esr|librewolf|LibreWolf|chromium|google-chrome|brave-browser|microsoft-edge|thorium)$",
    title = "^(File Upload|Open File|Choose File|Select File|Upload File|Abrir archivo|Seleccionar archivo|Subir archivo)$",
  },
  float = true,
  center = true,
  size = "70% 72%",
  opacity = "1.0 1.0",
})

-- Session components. Started from the compositor so they exit with it; when
-- the session came from uwsm they inherit its systemd scope. Optional tools are
-- probed first: a missing package must not produce a failed unit on every boot.
hl.on("hyprland.start", function()
  -- One managed bar: systemd restarts it if waybar dies, and `start` is
  -- idempotent, so a compositor reload cannot stack a second status line.
  hl.exec_cmd("systemctl --user start waybar.service")
  hl.exec_cmd("swaync")
  hl.exec_cmd("hypridle")
  -- Without a polkit agent, pkexec refuses to prompt from a keybind (there is no
  -- tty to read a password from), so every privileged applet looks broken.
  hl.exec_cmd("[ -x /usr/lib/hyprpolkitagent/hyprpolkitagent ] && { pgrep -x hyprpolkitagent >/dev/null || /usr/lib/hyprpolkitagent/hyprpolkitagent; }")
  hl.exec_cmd("command -v swayosd-server >/dev/null 2>&1 && swayosd-server")
  hl.exec_cmd("command -v hyprpaper >/dev/null 2>&1 && hyprpaper")
  -- Night light: hyprsunset applies colour temperature in the compositor, so
  -- there is no polling daemon and no extra GPU pass. Super+Alt+T toggles it.
  hl.exec_cmd("command -v hyprsunset >/dev/null 2>&1 && hyprsunset -t 6500")
  -- cliphist only records what a watcher feeds it; without this the Super+V
  -- history is permanently empty.
  hl.exec_cmd("command -v cliphist >/dev/null 2>&1 && wl-paste --type text --watch cliphist store")
  hl.exec_cmd("command -v cliphist >/dev/null 2>&1 && wl-paste --type image --watch cliphist store")
  -- Restore the wallpaper picked with Super+Alt+W (no-op when none was set).
  hl.exec_cmd("command -v archway >/dev/null 2>&1 && archway applet wallpaper --restore")
  -- Gaming mode is a session state: if the machine was shut down with it on,
  -- the profile, DND and idle come back to their saved values before the first
  -- poll of the bar.
  hl.exec_cmd("command -v archway >/dev/null 2>&1 && archway applet gaming reconcile")
end)
