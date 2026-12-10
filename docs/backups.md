# Backups

Two different problems, two different tools:

| Problem | Tool | Where |
|---|---|---|
| "Archway changed a file I wanted" | `archway backup` / `restore` | `~/.local/state/archway/backups/` |
| "The disk died" | `archway restic` | an encrypted restic repository you choose |

The first is a local undo button. The second is a real backup: encrypted,
deduplicated, incremental, and safe to store on a NAS, a USB disk or object
storage.

## Config snapshots (`archway backup`)

Before Archway writes over an existing configuration it copies it to
`~/.local/state/archway/backups/<timestamp>/` with a manifest. That is
automatic during `install`, `update`, `restore` and `import`.

```sh
archway backup            # snapshot the managed config paths now
archway backup list       # what is available
archway restore <id>      # restore one, with a safety backup of the current state
archway rollback          # restore the most recent
```

## Encrypted backups with restic

`restic` is installed by the `security-lab` profile and is also fine on a plain
developer machine.

```sh
# One-time setup. The password file must be readable only by you.
install -m 700 -d ~/.config/restic
openssl rand -base64 32 > ~/.config/restic/password
chmod 600 ~/.config/restic/password

archway restic init \
  --repo /run/media/you/backup/archway \
  --password-file ~/.config/restic/password \
  --paths "$HOME/.config/archway,$HOME/.local/share/engagements,$HOME/notes"
```

By default the backup covers:

- `~/.config/archway` — theme, profile and the restic layout itself.
- the engagements directory (`~/.local/share/engagements` unless
  `ARCHWAY_ENG_DIR` says otherwise).
- `~/notes`.

Nothing else is picked up implicitly, and `--one-file-system` keeps a mounted
share from turning a small backup into a huge one.

```sh
archway restic backup           # incremental; dry-run with --dry-run
archway restic snapshots        # what exists (--json for scripts)
archway restic check            # repository integrity
archway restic status --json    # timer state + last snapshot
```

The password is read from the file by restic itself. Archway stores the path,
never the secret, and never prints it.

### Automatic daily backup

```sh
archway restic timer install    # enable --now archway-restic.timer
archway restic timer status
archway restic timer remove     # leaves the repository and snapshots alone
```

The units are user units (`~/.config/systemd/user/archway-restic.{service,timer}`),
run only on AC power, and are `Persistent=true`, so a missed day is caught up at
the next boot. They are installed by chezmoi; `timer install` enables them.

### Restore drill

A backup you have never restored is a hope. Do this once per quarter, into a
scratch directory:

```sh
archway restic snapshots
archway restic restore latest --target /tmp/restore-drill
ls /tmp/restore-drill
```

`restore` always needs `--target`. Nothing is written into `$HOME` implicitly.

## Moving to a new machine

```sh
archway export --to ~/archway-$(hostname).tar.gz
# copy the file, install Archway there, then:
archway import --from ~/archway-newhost.tar.gz
```

The archive contains the theme and profile choice, the restic paths, the public
SSH keys and `pacman -Qqen`/`-Qqem` lists. It never contains private keys,
passwords, histories or browser data. `import` refuses archive entries that try
to escape the extraction directory, backs up what it replaces, and leaves the
package lists in `~/.config/archway/imported/` for a deliberate
`pacman -S --needed` run.

## What is never in a backup

- `~/.ssh` private keys, `~/.gnupg`, Bitwarden/KeePass databases.
- browser profiles and their cookies.
- anything under `loot/` that contains credentials unless you choose to add it;
  the engagements directory is included, so lock that repository.

Back up the restic password separately, or you will have an encrypted backup you
cannot open. Print it once, store it offline, and never commit it.
