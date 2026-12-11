# Git, SSH and signed commits

Archway configures git for every repository on the machine, but never stores an
identity: name, email and signing key are personal data and stay in
`~/.gitconfig` (or a per-directory `includeIf`).

## What Archway sets

`~/.config/git/config` (read before `~/.gitconfig`) sets rebase-on-pull,
`zdiff3` conflicts, rerere, histogram diffs, `delta` as pager and `nvim` as
editor. It also sets two things that change your workflow:

```ini
[core]
    hooksPath = ~/.config/git/hooks
[commit]
    gpgsign = true
[tag]
    gpgsign = true
[gpg]
    format = ssh
```

## Aliases and delta

`git st`, `lg`, `last`, `unstage`, `amend`, `fixup`, `root` and `branches` are
read-only or explicitly reversible helpers. `unstage` is `restore --staged`
(the modern spelling of `reset HEAD`), `amend` keeps the message and `fixup`
creates a `--fixup` commit for interactive rebase. No alias rewrites published
history or force-pushes.

`delta` is the pager with line numbers, hyperlinks and the palette's moved-line
colours; `interactive.diffFilter = delta --color-only` keeps `git add -p`
readable as well.

## Signed commits with your SSH key

Signing with SSH reuses the key you already push with; GitHub shows the commit
as **Verified** once the public key is registered as a *signing* key.

```sh
# 1. Point git at the public half of the key (not the private one).
git config --global user.signingkey ~/.ssh/id_ed25519.pub

# 2. Upload the same public key to GitHub twice:
#    Settings -> SSH and GPG keys -> New SSH key, once as "Authentication key"
#    and once as "Signing key".

# 3. Verify.
git commit --allow-empty -m "chore: verify signing"
git log --show-signature -1
```

`archway doctor` reports `git.signing` as a warning while `commit.gpgsign` is on
and `user.signingkey` is unset, because otherwise the failure appears at the
next commit instead of here.

Signed tags use the same mechanism: `git tag -s v1.0.0 -m "v1.0.0"`.

### FIDO2 keys

If you have a hardware key, `ed25519-sk` is strictly better than a file on disk:
the private half never leaves the token.

```sh
ssh-keygen -t ed25519-sk -O resident -O verify-required -C "archway fido2"
git config --global user.signingkey ~/.ssh/id_ed25519_sk.pub
```

`-O verify-required` asks for the PIN on every signature. Registration also
requires a touch, so a stolen laptop cannot sign a commit without the token.

## The global gitleaks hook

`core.hooksPath` points at `~/.config/git/hooks`, which contains one hook:
`pre-commit` runs `gitleaks protect --staged` and refuses the commit when it
finds something that looks like a secret. It runs in every repository,
including ones with no configuration of their own.

It never formats or rewrites staged content. Bypass it with
`git commit --no-verify` only after reading the finding; a false positive
belongs in the repository's `.gitleaks.toml`, not in a habit of skipping.

A project with its own `core.hooksPath` wins over the global one; that is git's
design and Archway does not fight it.

## SSH defaults

`~/.ssh/config` includes `~/.config/archway/ssh_config`, which sets:

- `ControlMaster auto` + `ControlPersist 10m` — the second `ssh`, `git push` or
  `scp` to the same host skips the handshake.
- `ServerAliveInterval 30` — long sessions survive NAT and suspend.
- `IdentitiesOnly yes` — only the key you named is offered.
- `HashKnownHosts yes` — no plaintext hostnames in `known_hosts`.
- Modern KEX/host-key algorithms and `ConnectTimeout 10`.

Keys, hosts and known hosts are never managed by Archway. The include is a
single line, so removing it is a one-line rollback.

## Conventions

Commits are Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`,
`test:`, `chore:`), atomic, and signed. `just` runs the repository checks.
