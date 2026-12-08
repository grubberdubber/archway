"""Archway colours for mitmproxy's console.

mitmproxy only ships fixed palettes (dark, light, solarized), but their console
reads the palette from ``mitmproxy.tools.console.palettes`` at start-up. This
addon replaces the ``dark`` entry with one built from the active Archway theme,
so the proxy UI uses the same blue/green/yellow the terminal does.

The colours come from ``~/.config/archway/theme.d/starship.toml`` — the rendered
palette every theme writes — so a theme change needs no edit here. If the file
is missing (or the palette is incomplete) the addon falls back to mitmproxy's
own dark palette instead of failing.

Enabled by ``~/.config/mitmproxy/config.yaml`` (``console_palette: dark``).
"""

from __future__ import annotations

import os
import tomllib
from pathlib import Path

from mitmproxy.tools.console import palettes

FALLBACK = {
    "bg": "#0B0F14",
    "surface": "#11161D",
    "surface_alt": "#1A212B",
    "text": "#E6EDF3",
    "text_muted": "#9BA7B4",
    "primary": "#8AB4F8",
    "secondary": "#81C995",
    "tertiary": "#FDD663",
    "error": "#F28B82",
}


def _theme() -> dict[str, str]:
    config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    path = config / "archway/theme.d/starship.toml"
    try:
        with path.open("rb") as handle:
            data = tomllib.load(handle)
        palette = data["palettes"][data["palette"]]
        merged = dict(FALLBACK)
        merged.update({k: v for k, v in palette.items() if isinstance(v, str)})
        return merged
    except (OSError, KeyError, TypeError, tomllib.TOMLDecodeError):
        return dict(FALLBACK)


def _build() -> type[palettes.Palette]:
    colors = _theme()
    bg = colors.get("bg", FALLBACK["bg"])
    surface = colors.get("surface", bg)
    surface_alt = colors.get("surface_alt", surface)
    text = colors.get("text", FALLBACK["text"])
    muted = colors.get("text_muted", FALLBACK["text_muted"])
    primary = colors.get("primary", FALLBACK["primary"])
    secondary = colors.get("secondary", FALLBACK["secondary"])
    tertiary = colors.get("tertiary", FALLBACK["tertiary"])
    error = colors.get("error", FALLBACK["error"])
    orange = colors.get("orange", tertiary)
    purple = colors.get("purple", secondary)

    base = palettes.Dark()
    low = {field: base.low[field] for field in base._fields}
    low.update(
        {
            "background": ("default", "default"),
            "title": (f"{primary},bold", "default"),
            "heading": (bg, primary),
            "heading_key": (f"{bg},bold", primary),
            "heading_inactive": (muted, surface_alt),
            "key": (f"{primary},bold", "default"),
            "head": (f"{primary},bold", "default"),
            "text": (text, "default"),
            "option_selected": (bg, primary),
            "option_selected_key": (f"{bg},bold", primary),
            "option_active": (tertiary, "default"),
            "option_active_selected": (bg, tertiary),
            "method_get": (secondary, "default"),
            "method_post": (tertiary, "default"),
            "method_put": (orange, "default"),
            "method_delete": (error, "default"),
            "method_head": (muted, "default"),
            "method_other": (purple, "default"),
            "method_http2_push": (muted, "default"),
            "scheme_http": (tertiary, "default"),
            "scheme_https": (secondary, "default"),
            "scheme_ws": (primary, "default"),
            "scheme_wss": (secondary, "default"),
            "scheme_tcp": (purple, "default"),
            "scheme_udp": (purple, "default"),
            "scheme_dns": (primary, "default"),
            "scheme_quic": (secondary, "default"),
            "scheme_other": (muted, "default"),
            "url_punctuation": (muted, "default"),
            "url_domain": (primary, "default"),
            "url_filename": (text, "default"),
            "url_extension": (muted, "default"),
            "url_query_key": (secondary, "default"),
            "url_query_value": (tertiary, "default"),
            "content_none": (muted, "default"),
            "content_text": (text, "default"),
            "content_script": (tertiary, "default"),
            "content_media": (secondary, "default"),
            "content_data": (primary, "default"),
            "content_raw": (orange, "default"),
            "content_other": (purple, "default"),
            "focus": (bg, primary),
            "code_200": (secondary, "default"),
            "code_300": (tertiary, "default"),
            "code_400": (orange, "default"),
            "code_500": (error, "default"),
            "code_other": (error, "default"),
            "alert": (tertiary, "default"),
            "warn": (orange, "default"),
            "error": (error, "default"),
            "header": (primary, "default"),
            "highlight": (f"{text},bold", "default"),
            "intercept": (orange, "default"),
            "replay": (secondary, "default"),
            "mark": (error, "default"),
            "from_client": (primary, "default"),
            "to_client": (error, "default"),
            "focusfield": (bg, primary),
            "focusfield_error": (bg, error),
            "field_error": (error, surface),
            "editfield": (text, surface),
            "commander_command": (f"{text},bold", "default"),
            "commander_invalid": (error, "default"),
            "commander_hint": (muted, "default"),
        }
    )

    class Archway(palettes.Palette):
        pass

    Archway.low = low
    Archway.high = {}
    return Archway


def load(loader) -> None:
    """Called by mitmproxy before the console builds its palette."""
    palettes.palettes["dark"] = _build()()
