# Network and Wi-Fi

Archway talks to NetworkManager through `nmcli`; the menu is
`run/archway applet network` (`Super+Shift+N`) and the bar shows the active SSID.

## Why the password was asked every time

NetworkManager keeps a Wi-Fi secret in one of two places:

| `wifi-sec.psk-flags` | Where the PSK lives | Prompt behaviour |
|---|---|---|
| `0` (none) | NetworkManager's own connection file, root-owned, mode `0600` | connects on its own |
| `2` (agent-owned, **default**) | a running keyring agent (`gnome-keyring`, `kwallet`) | asks on every connect if no agent holds the secret |

A Hyprland session started without a display manager has no unlocked keyring
agent, so the agent-owned default degrades into "type the password again" on
every boot and after every suspend. Archway therefore stores the PSK in the
connection file:

- connecting from the network menu runs
  `nmcli connection modify <name> wifi-sec.psk-flags 0` right after a
  successful connect;
- `archway applet network --remember` (and the *Keep saved passwords* row in
  the menu) applies the same flag to the networks that were saved earlier.

The menu also tries the saved profile first: if the network is already known,
`nmcli device wifi connect` reuses its PSK and rofi is not shown. The password
prompt appears only when that attempt fails (for example, the password changed
on the router), and a successful retry updates the stored secret.

The secret stays root-owned and `0600`; it is not written to Archway state,
logs or the repository. To hand a network back to the keyring:

```sh
nmcli connection modify '<name>' wifi-sec.psk-flags 2
```

802.1X/EAP networks and captive portals have no PSK to keep; they still ask for
credentials, which is expected.

## Diagnosis

```sh
netdiag host.example        # trippy TUI (mtr when trippy is absent)
netdiag --report host       # ten report rounds, for a ticket
netwatch                    # per-process bandwidth (bandwhich)
```

`netdiag` never silently downgrades: without a TTY it prints the report mode,
and the report cycles are fixed at ten so two runs are comparable. `netwatch`
uses `bandwhich` when it can read the interfaces; `nethogs` and `iftop` need
root, so the helper tells you to run them yourself instead of escalating.

## Command line

```sh
network.sh status [--json]      # "SSID (connected)" or "wifi off"
network.sh --rofi               # interactive menu
network.sh --wifi on|off
network.sh --connect '<ssid>'   # saved profile first; rofi only if it fails
network.sh --remember           # stop re-asking on saved networks
network.sh --dry-run …          # print the nmcli calls, change nothing
```

The menu shows signal strength, a lock glyph for secured networks and a
`(connected)` marker on the active one; it never prints the password, and the
password entry is a single masked rofi line rather than a full window.
