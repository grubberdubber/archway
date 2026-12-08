# Security lab

Archway separates **the host** from **the lab**. The host stays a normal
developer machine; the lab is disposable and isolated. This is the difference
between a productive workstation and a machine full of offensive tools that can
leak into daily life.

## Layers

| Layer | Runs where | Contents |
|---|---|---|
| Host | Archway profile `security-lab` | `distrobox`, `podman`, `qemu-full`/`libvirt`/`virt-manager`, `swtpm`, `wireguard-tools`, `openvpn`, `satty`, `asciinema`, `grim`/`slurp`, `mat2`, `exiftool`, `mitmproxy`, `wireshark-cli`, `tcpdump`, `restic` |
| Container | `distrobox` with Kali or BlackArch | `nmap`, `ffuf`, `feroxbuster`, `sqlmap`, `nuclei`, `hashcat`, `john`, `hydra`, `impacket`, `netexec`, `bloodhound`, `enum4linux-ng`, … |
| VM | QEMU/KVM with snapshots | malware analysis, Active Directory labs, Windows targets, Metasploit |

Install the host layer explicitly:

```sh
archway install --profile security-lab      # shows the legal notice, asks first
archway profile add dev-productivity        # optional: tig, trivy, syft, typst, …
```

The profile installs the VM and evidence layer only. It never installs offensive
tooling on the host.

## The lab container

```sh
distrobox create --name kali --image docker.io/kalilinux/kali-rolling
distrobox enter kali
sudo apt update && sudo apt install -y nmap ffuf sqlmap hashcat
```

or, for BlackArch tooling, a dedicated distrobox image. Nothing is added to the
base system, and removing the container removes the tools.

## What Archway deliberately does not install

- **Burp Suite / Caido / Metasploit** — manual install inside the lab, with a
  browser profile dedicated to the lab and its CA installed only there.
- **BlackArch as a whole** or any package group: tools are chosen one by one.
- **GIMP/Krita by default** — `satty` covers annotations; `draw.io`, Mermaid and
  `typst` cover diagrams and reports.
- **Wordlist dumps** in the repo: `seclists` is a package, and its size and
  licence are shown before installing.
- **Any service listening on `0.0.0.0`**, persistence, tunnels or offensive
  units on the host.

## Rules

- Only use these tools on systems you own or are authorised in writing to test.
- Malware goes in a VM with snapshots, no shared folders and no clipboard; a
  container is not a security boundary for hostile code.
- Keep the lab VPN separate from any personal VPN, and never leave a lab tunnel
  up when you are done.
- Screenshots and notes must not contain tokens, cookies or credentials:
  `mat2` and `exiftool` strip metadata before sharing.
- `restic` backups live outside the machine; restore one before trusting them.

## mitmproxy

`mitmproxy` follows the desktop theme. `dotfiles/dot_config/mitmproxy/
config.yaml` selects the console palette and loads
`addons/archway_theme.py`, which rebuilds mitmproxy's `dark` palette from
`~/.config/archway/theme.d/starship.toml`. Change the theme and the proxy UI
changes with it; no addon edit and no opaque background. Terminal, mitmproxy,
fzf and the rest of the stack share one palette.

## Evidence workflow

1. `satty` to annotate a screenshot, `grim -g "$(slurp)"` for the capture.
2. `asciinema rec` (or `rec` from the shell) for a terminal session.
3. Markdown notes in the project repository, then `typst` or `pandoc-cli` for the
   report.
4. `sha256sum` every artefact and store the hashes in the note.
