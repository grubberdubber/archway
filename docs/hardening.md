# Hardening

Archway installs the tools, not the policy. Everything below is a deliberate
choice you make once, with the command that makes it and the way back. None of
it is applied by the installer, because a firewall or an encrypted DNS resolver
that appears without consent is exactly what this project refuses to do.

`archway doctor` checks the state of each item and reports a warning, never a
failure.

## Firewall

Deny incoming, allow outgoing, and only then open what you actually serve.

```sh
sudo pacman -S nftables

# /etc/nftables.conf — minimal host policy
sudo tee /etc/nftables.conf >/dev/null <<'EOF'
#!/usr/sbin/nft -f
flush ruleset
table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iif lo accept
    ip protocol icmp accept
    ip6 nexthdr ipv6-icmp accept
  }
  chain forward { type filter hook forward priority 0; policy drop; }
  chain output  { type filter hook output  priority 0; policy accept; }
}
EOF
sudo systemctl enable --now nftables
```

`ufw` is a friendlier front end for the same thing (`ufw default deny incoming`,
`ufw default allow outgoing`, `ufw enable`). Pick one; do not run both.

Do not open SSH "to test it": if you need it, `nft add rule inet filter input
tcp dport 22 accept` and remove it afterwards.

## Outbound visibility

```sh
sudo systemctl enable --now opensnitchd
```

opensnitch asks once per new outbound connection. It is noisy for the first day
and invaluable the first time a `curl | sh`-style installer tries to phone home.
Rules are per-process and per-destination; keep the default prompt, not
"allow everything".

## MAC address randomisation

Per connection, so your home network can still recognise the laptop while public
Wi-Fi cannot track it:

```sh
nmcli connection modify "<wifi-name>" wifi.cloned-mac-address stable
nmcli connection up "<wifi-name>"
```

`stable` keeps one random address per network; `random` changes every connect.
Also randomise scan probes system-wide:

```sh
sudo tee /etc/NetworkManager/conf.d/00-macrandomize.conf >/dev/null <<'EOF'
[device*]
wifi.scan-rand-mac-address=yes
EOF
sudo systemctl reload NetworkManager
```

## DNS over TLS

`systemd-resolved` with DoT, falling back instead of breaking when a resolver
does not support it:

```sh
sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee /etc/systemd/resolved.conf.d/dns-over-tls.conf >/dev/null <<'EOF'
[Resolve]
DNS=1.1.1.1#cloudflare-dns.com 9.9.9.9#dns.quad9.net
DNSOverTLS=yes
DNSSEC=allow-downgrade
EOF
sudo systemctl restart systemd-resolved
resolvectl status | head -20
```

Archway deliberately does not force a resolver: a VPN or a lab network may need
its own DNS, and `resolvectl` per-link configuration is the right tool there.

## Running untrusted binaries

The `jail` helper (zsh) runs a command with a read-only root, a private `/tmp`,
an empty `$HOME` and no network:

```sh
jail ./poc
jail -n ./client 192.0.2.10 80    # -n keeps the network
```

It is `bubblewrap` under the hood: no daemon, no images, nothing left behind.
For GUI applications, `firejail firefox` uses per-app profiles instead.

Never run a downloaded PoC as your normal user without one of the two. A
`curl -o poc && ./poc` is a decision, not a step.

## Wireshark without root

```sh
sudo usermod -aG wireshark "$USER"    # log out and back in
```

If the group does not exist, the alternative is a capability on `dumpcap`:

```sh
sudo groupadd -r wireshark
sudo chgrp wireshark /usr/bin/dumpcap
sudo chmod 750 /usr/bin/dumpcap
sudo setcap cap_net_raw,cap_net_admin+eip /usr/bin/dumpcap
```

A pacman upgrade of `wireshark-cli` resets that capability; the group
membership is the durable option.

The display filters Archway ships (`~/.config/wireshark/dfilters`) cover HTTP,
DNS, TLS, SMB, Kerberos, LDAP, RDP and a beaconing heuristic. They are bookmarks,
not a monitoring setup.

## USB and firmware

```sh
sudo pacman -S usbguard fwupd
sudo usbguard generate-policy > /etc/usbguard/rules.conf
sudo systemctl enable --now usbguard
fwupdmgr get-updates
```

`usbguard` blocks new USB devices until you allow them; generate the policy with
your devices plugged in, or you will lock out your keyboard.

## SSH keys

`~/.ssh` must be `700`, keys `600`. `archway doctor` checks the directory mode.
Use `ed25519-sk` (FIDO2) for anything that matters; see [git.md](git.md).

## What Archway will not do

- Enable a firewall, a resolver or a VPN for you.
- Add `setcap` to a binary without showing the command.
- Disable AppArmor/SELinux, or open a port "temporarily".
- Install offensive tooling on the host: that is what `lab` is for.
