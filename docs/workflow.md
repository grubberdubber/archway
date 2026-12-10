# Daily workflow

Everything here is optional, keyboard-first, and fails with a clear message when
its dependency is missing. Nothing contacts a network unless the command names a
host.

## Per-project environments

`direnv` loads an `.envrc` when you enter a directory; `mise` pins the language
versions. Together they mean `node -v` is the version the project asked for.

```sh
# .envrc
use mise
export DATABASE_URL=postgres://localhost/dev
```

`strict_env = true` (in `~/.config/direnv/direnv.toml`) makes direnv refuse a
half-loaded environment. `archway eng` writes an `.envrc` for each engagement
with `use mise`, `ENG_DIR` and `WORDLISTS` already set.

## Engagements

```sh
eng acme              # create ~/.local/share/engagements/acme
eng use acme          # activate it in this shell (ENG_DIR, ENG_NAME)
cd "$ENG_DIR" && direnv allow
eng                   # list engagements
eng status            # target, scan/evidence/note counts
```

The tree:

```text
acme/
  TARGET          scope and authorisation reference
  report.md       finding skeleton
  .envrc          dirs, mise, wordlists
  recon/  scans/  loot/  notes/  evidence/
```

`scan`, `fuzz`, `note` and `evidence` all write here when `ENG_DIR` is set, and
into `./scans` or `./evidence` otherwise. Nothing is written into `$HOME` and
nothing is uploaded.

## Scans that keep their evidence

```sh
scan 10.10.10.5 -sV -sC                 # -> scans/10.10.10.5-<stamp>.{nmap,gnmap,xml}
fuzz https://10.10.10.5/FUZZ -w "$WORDLISTS/Discovery/Web-Content/raft-medium-directories.txt"
```

`scan` refuses a target that starts with `-`, refuses to run twice into the same
name, and always sets `-oA`. `fuzz` writes JSON into `scans/` and reads its
defaults from `~/.config/ffuf/ffufrc` (threads, recursion depth, extensions,
404 filtering).

`WORDLISTS` points at `/usr/share/seclists` when the `seclists` package is
installed.

## Notes and evidence

```sh
note "found /admin without auth on 10.10.10.5"   # timestamped line
note                                             # usage, not a crash
```

`note` appends to `notes/<today>.md` inside the engagement (or
`~/.local/share/archway/notes`), so a finding and the scan that produced it live
in the same directory.

```sh
evidence          # region screenshot, annotate in satty, saved to evidence/
```

`Super+Alt+O` opens today's note in a full terminal; `Super+Shift+grave` toggles
the notes scratchpad.

## Scratchpads

| Chord | What |
|---|---|
| `Super+grave` | terminal on a special workspace (keeps history) |
| `Super+Shift+grave` | today's note |
| `Super+Alt+O` | today's note, full terminal |

They are Hyprland special workspaces: no tiling slot, no workspace lost, and the
window stays alive between toggles.

## Lab containers and VPNs

```sh
lab create kali --image docker.io/kalilinux/kali-rolling
lab enter kali           # offensive tooling lives here, not on the host
lab                      # list lab-* containers
lab rm kali              # asks you to type the name
```

`Super+Alt+D` opens the picker. Containers are always prefixed `lab-`, so the
command cannot touch anything Archway did not create.

```sh
vpn            # list profiles
vpn up lab     # connect with ipv4/ipv6 never-default pinned
vpn down lab
```

`Super+Shift+V` is the rofi picker. A lab VPN that becomes the default route
silently sends your package downloads through the client network; the applet
prevents that. `--allow-default-route` restores NetworkManager's behaviour.

The Firefox lab profile is separate from daily browsing:

```sh
archway applet firefox lab --proxy 127.0.0.1:8080 --ca ~/labs/burp-ca.pem
# then launch: firefox -P archway-lab -no-remote   (Super+Alt+B)
```

## Running what you download

```sh
jail ./poc               # read-only root, empty HOME, no network
jail -n ./client host 80 # keep the network, still isolated
```

## Crackers with fixed state

`hashcat` is wrapped: potfile, sessions and restore files live under
`~/.local/share/hashcat`, never in the current directory. `JOHN` points at
`~/.local/share/john`. Both tools belong in the lab container anyway.

## System

```sh
jerr             # failed units and priority-3 messages this boot
jfollow hyprland # follow one unit
junit waybar 120 # last 120 lines
nightlight       # 4000 K; `nightlight off` resets
backup-status    # restic timer state
```

## Toolchains

| File | Effect |
|---|---|
| `~/.config/ruff/ruff.toml` | lint rules (E,F,I,B,UP,SIM,S,RUF), 88 columns |
| `~/.config/uv/uv.toml` | clone links, managed Pythons, bytecode compiled |
| `~/.cargo/config.toml` | mold linker via clang, sccache commented and opt-in |
| `~/.npmrc` | `engine-strict=true`, `audit-level=high` |

A project's own configuration always wins; these are the floor, not a policy.

## Text expansion

`espanso` (AUR: `espanso-wayland`) ships `:date`, `:ts`, `:iso`, a `:finding`
skeleton, `:scan`, `:ffuf` and `:nmapfull`. Personal snippets belong in
`~/.config/espanso/match/private.yml`, which is not tracked.

```sh
espanso service register
espanso start
```
