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

## Per-engagement lab containers

```sh
lab create acme --image docker.io/kalilinux/kali-rolling
lab enter acme
```

`lab` only sees containers it created (`lab-*`), validates the name, never runs
`sudo` and asks you to type the container name before deleting it. Tools
installed inside are removed with the container; the host stays clean. Use one
container per engagement so a client's artefacts do not mix.

## Lab VPN without a default route

```sh
vpn              # list profiles
vpn up acme      # pin ipv4/ipv6 never-default, then connect
vpn down acme
```

Pinning never-default is the point: a lab tunnel that becomes the default route
sends every download and browser tab through the client network. The applet
modifies the NetworkManager profile before connecting; `--allow-default-route`
leaves NetworkManager alone.

## Capture without root, and filters per case

```sh
sudo usermod -aG wireshark "$USER"   # log out and back in
```

The filters in `~/.config/wireshark/dfilters` appear as bookmarks: HTTP, DNS,
TLS, SMB, Kerberos, LDAP, RDP, clear-text credentials and a SYN-only beaconing
heuristic. A pacman upgrade does not remove a group; see
[hardening.md](hardening.md) for the `setcap` alternative.

### Profiles per case

`~/.config/wireshark/profiles/` ships three ready profiles:

- **web** — method/host/URI/status columns, HTTP errors and requests tinted;
- **ad** — Kerberos, LDAP, SMB and NTLM rules, name resolution off so the
  capture does not leak engagement hostnames to DNS;
- **net** — delta-time column, retransmissions, duplicate ACKs and ICMP tinted,
  checksum validation on because a bad checksum is the finding.

Choose one in *Edit > Configuration Profiles*. `pcap <interface>` writes a
`.pcapng` into `captures/` (engagement or cwd) without `sudo`; `pcap` with no
arguments lists interfaces. Membership in the `wireshark` group is still the
privilege grant, never a setuid wrapper.

## SQL injection and WordPress

`sqlmap` is wrapped so every session writes into
`scans/sqlmap/` inside the engagement. `sqlmap-profile` adds a named tamper set:

```sh
sqlmap-profiles                    # basic | waf | heavy
sqlmap -u 'https://target/item?id=1' --batch
sqlmap-profile waf -u 'https://target/item?id=1' --batch
```

The wrapper never forces `--batch`, `--risk` or `--level`; those change what
the tool does, and the operator owns that decision. `wpscan` always writes
`scans/wpscan/wpscan-<stamp>.json` unless `--output` is given.

## Fuzzing defaults

`~/.config/ffuf/ffufrc` sets 40 threads, a 10 s timeout, depth-2 recursion,
extension lists and 404/empty filtering. `fuzz <url>` wraps ffuf so every run
lands in `scans/fuzz-<stamp>.json` inside the engagement instead of scrolling
away in a terminal.

## proxychains without surprises

`~/.proxychains/proxychains.conf` uses `strict_chain` with `proxy_dns`, pointing
at a local Burp/ZAP listener; Tor and a jump host are commented examples. DNS is
resolved at the proxy, so the target never sees a query from this host.

## Notes and evidence in the engagement

```sh
note "admin panel reachable without auth"   # notes/<today>.md
scan 10.10.10.5 -sV -sC                     # scans/<target>-<stamp>.{nmap,xml,gnmap}
evidence                                    # evidence/<stamp>.png, annotated
```

`eng <name>` creates `report.md` with a finding skeleton and the `.envrc` that
sets `ENG_DIR`, `use mise` and `WORDLISTS`. `eng use <name>` activates it in the
current shell.

## Evidence workflow

1. `satty` to annotate a screenshot, `grim -g "$(slurp)"` (or `evidence`) for
   the capture.
2. `asciinema rec` (or `rec` from the shell) for a terminal session.
3. Markdown notes in the engagement, then `typst` or `pandoc-cli` for the
   report.
4. `sha256sum` every artefact and store the hashes in the note.

## Backups of the whole lab

```sh
archway restic init --repo /run/media/you/vault/archway \
  --password-file ~/.config/restic/password
archway restic timer install
```

The engagements directory, notes and Archway config are encrypted and
incremental; the restic password is never stored by Archway. See
[backups.md](backups.md).
