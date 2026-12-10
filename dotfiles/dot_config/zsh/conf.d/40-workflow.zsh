# SPDX-License-Identifier: GPL-3.0-or-later
# Workflow helpers for programming and authorised security work.
#
# Rules: no network calls unless the command name says so, no automation of
# offensive actions, no hidden state, and every dependency is optional. These
# are conveniences; the real tools stay where they belong.

# cd to the root of the current git repository.
croot() {
  local root
  root=$(git rev-parse --show-toplevel 2> /dev/null) || {
    print -u2 -- "croot: not inside a git repository"
    return 1
  }
  cd -- "$root" || return 1
}

# Serve the current directory over loopback only (never 0.0.0.0 by accident).
serve() {
  local port=${1:-8000} root=${2:-.}
  if (( ! $+commands[python3] )); then
    print -u2 -- "serve: python3 is required"
    return 1
  fi
  print -- "http://127.0.0.1:${port}/ (Ctrl-C to stop)"
  python3 -m http.server "$port" --bind 127.0.0.1 --directory "$root"
}

# Kill whatever listens on a TCP port. lsof is preferred; fuser is the fallback.
killport() {
  local port=${1:?usage: killport <port>} pids=''
  if (( $+commands[lsof] )); then
    pids=$(lsof -ti "tcp:${port}" 2> /dev/null)
  elif (( $+commands[fuser] )); then
    pids=$(fuser -n tcp "$port" 2> /dev/null)
  fi
  if [[ -z ${pids// /} ]]; then
    print -u2 -- "killport: nothing listening on ${port}"
    return 1
  fi
  print -r -- "$pids" | xargs -r kill
}

# Pick a process with fzf and send it SIGTERM.
fkill() {
  if (( ! $+commands[fzf] )); then
    print -u2 -- "fkill: fzf is required"
    return 1
  fi
  local pid
  pid=$(ps -eo pid=,user=,pcpu=,pmem=,comm= --sort=-pcpu |
    fzf --header='pid user cpu% mem% command' | awk '{ print $1 }') || return 1
  [[ -n $pid ]] || return 1
  kill "$pid"
}

# HTTP status, time and size in one line.
status() {
  local url=${1:?usage: status <url>}
  curl -sS -o /dev/null --max-time 20 -w '%{http_code}  %{time_total}s  %{size_download}B  %{url_effective}\n' -- "$url"
}

# Response headers only, following redirects.
headers() {
  local url=${1:?usage: headers <url>}
  curl -fsSIL --max-time 20 -- "$url"
}

# Certificate subject, issuer and validity for an https host.
cert() {
  local host=${1:?usage: cert <host-or-url>}
  host=${host#*://}
  host=${host%%/*}
  host=${host%%:*}
  if (( ! $+commands[openssl] )); then
    print -u2 -- "cert: openssl is required"
    return 1
  fi
  print | timeout 15 openssl s_client -servername "$host" -connect "${host}:443" 2> /dev/null |
    openssl x509 -noout -subject -issuer -dates
}

# Pretty-print JSON from a file or stdin.
json() {
  if (( $+commands[jq] )); then
    jq -C . "${1:--}"
  else
    python3 -m json.tool "${1:--}"
  fi
}

# SHA-256 for files or stdin, with the algorithm named in the output.
sha() {
  if (($#)); then
    sha256sum -- "$@"
  else
    sha256sum
  fi
}

# Base64 from stdin (single line) and back.
b64e() { base64 -w0; print; }
b64d() { base64 -d; }

# Percent-encode / decode a single line, e.g. for payloads and query strings.
urlenc() {
  python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.stdin.read().rstrip("\n"), safe=""))'
}

urldec() {
  python3 -c 'import sys,urllib.parse; print(urllib.parse.unquote(sys.stdin.read().rstrip("\n")))'
}

# Decode the header and payload of a JWT without verifying it. Local only.
jwt() {
  local token=${1:-$(</dev/stdin)}
  python3 - "$token" << 'PY'
import base64
import json
import sys

parts = sys.argv[1].strip().split(".")
for name, part in zip(("header", "payload"), parts[:2]):
    part += "=" * (-len(part) % 4)
    print(f"-- {name} --")
    print(json.dumps(json.loads(base64.urlsafe_b64decode(part)), indent=2, ensure_ascii=False))
PY
}

# ISO-8601 timestamp and unix epoch, for logs and notes.
now() { date -Ins; }
epoch() { date +%s; }

# Jump to a directory picked by fuzzy search, without typing the path.
fcd() {
  if (( ! $+commands[fzf] )); then
    print -u2 -- "fcd: fzf is required"
    return 1
  fi
  local dir
  if (( $+commands[fd] )); then
    dir=$(fd --type d --hidden --exclude .git --exclude node_modules | fzf --prompt='dir> ') || return 1
  else
    dir=$(find . -type d -not -path '*/.git/*' | fzf --prompt='dir> ') || return 1
  fi
  cd -- "$dir" || return 1
}

# A/AAAA/MX in one shot, with a resolver fallback.
dns() {
  local name=${1:?usage: dns <name>}
  if (( $+commands[dig] )); then
    print -r -- '-- A --'
    dig +short A -- "$name"
    print -r -- '-- AAAA --'
    dig +short AAAA -- "$name"
    print -r -- '-- MX --'
    dig +short MX -- "$name"
  elif (( $+commands[resolvectl] )); then
    resolvectl query -- "$name"
  else
    getent ahosts -- "$name"
  fi
}

# Create and activate a project-local virtualenv, so test tools stay out of
# the system Python.
venv() {
  local dir=${1:-.venv}
  if (( ! $+commands[python3] )); then
    print -u2 -- "venv: python3 is required"
    return 1
  fi
  [[ -d $dir ]] || python3 -m venv "$dir" || return 1
  source "$dir/bin/activate"
}

# Interactive zoxide jump: pick a directory from the frecency database and cd
# there. `cd` itself already matches with zoxide; this is the picker variant.
zi() {
  if (( ! $+commands[zoxide] )); then
    print -u2 -- "zi: zoxide is required"
    return 1
  fi
  local dir
  dir=$(zoxide query -i) || return 1
  cd -- "$dir" || return 1
}

# Load per-project variables from a .env file without ever printing the values.
# direnv handles .envrc automatically; this is the manual, auditable path.
loadenv() {
  local file=${1:-.env} mode
  if [[ ! -r $file ]]; then
    print -u2 -- "loadenv: cannot read $file"
    return 1
  fi
  mode=$(stat -c '%a' -- "$file" 2> /dev/null)
  if [[ -n $mode ]] && ((8#$mode & 8#077)); then
    print -u2 -- "loadenv: warning: $file is readable by group/others; chmod 600 it"
  fi
  set -a
  source -- "$file"
  set +a
  print -r -- "loaded $file"
}

# Random password from the kernel CSPRNG (openssl), printed on one line.
passgen() {
  local len=${1:-24}
  if (( ! $+commands[openssl] )); then
    print -u2 -- "passgen: openssl is required"
    return 1
  fi
  openssl rand -base64 $(((len * 3 + 3) / 4)) | tr -d '\n' | cut -c 1-"$len"
  print
}

# Attach to a tmux session, or create it if it does not exist. The prefix is
# C-b; a bare C-b outside tmux does nothing, so start here first.
tm() {
  if (( ! $+commands[tmux] )); then
    print -u2 -- 'tm: tmux is not installed'
    return 1
  fi
  tmux new-session -A -s "${1:-main}"
}

# Pick a project from zoxide and jump into its own tmux session. Inside a
# session it switches the client instead of nesting a second tmux.
tp() {
  local dir name
  if (( ! $+commands[tmux] )); then
    print -u2 -- 'tp: tmux is not installed'
    return 1
  fi
  if (( $+commands[zoxide] && $+commands[fzf] )); then
    dir=$(zoxide query -l |
      fzf --prompt='project> ' --height=50% \
        --preview 'eza --tree --level=1 --icons=always --color=always -- {} 2>/dev/null' 2> /dev/null) || return 1
  else
    print -u2 -- 'tp: zoxide and fzf are required'
    return 1
  fi
  [[ -n $dir ]] || return 1
  name=${dir:t}
  if [[ -n ${TMUX-} ]]; then
    tmux has-session -t "=$name" 2> /dev/null ||
      tmux new-session -d -s "$name" -c "$dir" || return 1
    tmux switch-client -t "=$name"
  else
    tmux new-session -A -s "$name" -c "$dir"
  fi
}

# eng — engagements. `eng <name>` scaffolds one; `eng use <name>` activates it in
# the current shell; `eng` lists them. Everything a lab produces lands in the
# engagement tree, never in $HOME. It never contacts a target or invents scope.
_eng_root() {
  print -r -- "${ARCHWAY_ENG_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/engagements}"
}

eng() {
  local action=${1:-list} root dir name
  root=$(_eng_root)

  case $action in
    list | '')
      if [[ ! -d $root ]]; then
        print -r -- "no engagements yet. create one: eng <name>"
        return 0
      fi
      print -r -- "engagements in $root${ENG_NAME:+ (active: $ENG_NAME)}"
      for dir in "$root"/*(N/); do
        printf '  %-24s %s\n' "${dir:t}" "$([[ -e $dir/TARGET ]] && head -c 60 -- "$dir/TARGET" 2> /dev/null)"
      done
      return 0
      ;;
    use)
      name=${2:?usage: eng use <name>}
      dir="$root/$name"
      [[ -d $dir ]] || { print -u2 -- "eng: no such engagement: $name"; return 1; }
      export ENG_NAME=$name ENG_DIR=$dir
      print -r -- "eng: $name active ($dir)"
      return 0
      ;;
    status)
      [[ -n ${ENG_DIR:-} && -d $ENG_DIR ]] || { print -u2 -- 'eng: no active engagement (eng use <name>)'; return 1; }
      print -r -- "engagement: $ENG_NAME"
      print -r -- "dir:        $ENG_DIR"
      [[ -s $ENG_DIR/TARGET ]] && print -r -- "target:     $(head -n1 -- "$ENG_DIR/TARGET")"
      print -r -- "scans:      $(ls -1 "$ENG_DIR/scans" 2> /dev/null | wc -l)"
      print -r -- "evidence:   $(ls -1 "$ENG_DIR/evidence" 2> /dev/null | wc -l)"
      print -r -- "notes:      $(ls -1 "$ENG_DIR/notes" 2> /dev/null | wc -l)"
      return 0
      ;;
  esac

  # Anything else is a name to create.
  name=$action
  if [[ $name == */* || $name == .* || $name == -* ]]; then
    print -u2 -- "eng: invalid name: $name"
    return 2
  fi
  dir="$root/$name"
  if [[ -e $dir ]]; then
    print -u2 -- "eng: already exists: $dir"
    return 1
  fi
  mkdir -p -- "$dir"/{recon,scans,loot,notes,evidence} || return 1
  # Captures and loot are credentials-adjacent: keep them private to the user.
  chmod 700 -- "$dir" || return 1
  : >| "$dir/TARGET" || return 1
  {
    print -r -- "export ENG_NAME='$name'"
    print -r -- "export ENG_DIR='$dir'"
    # A per-engagement toolchain: mise reads the pin if the project has one.
    print -r -- 'command -v mise >/dev/null 2>&1 && use mise'
    print -r -- 'export WORDLISTS=${WORDLISTS:-/usr/share/seclists}'
  } >| "$dir/.envrc" || return 1
  {
    print -r -- "# $name"
    print -r -- ''
    print -r -- "- started: $(date -Ins)"
    print -r -- '- scope: write it in TARGET (signed authorisation on file)'
    print -r -- '- rules: own systems, CTF/lab, or signed client scope only'
    print -r -- ''
    print -r -- '## Log'
  } >| "$dir/notes/log.md" || return 1
  {
    print -r -- "# $name — report"
    print -r -- ''
    print -r -- '## Scope' && print -r -- ''
    print -r -- '- Assets:' && print -r -- '- Window:' && print -r -- '- Authorisation:'
    print -r -- '' && print -r -- '## Summary' && print -r -- ''
    print -r -- '## Findings' && print -r -- ''
    print -r -- '### F-01 — ' && print -r -- ''
    print -r -- '**Severity:**  **CVSS:**  ' && print -r -- ''
    print -r -- '**Evidence:** `evidence/`  ' && print -r -- ''
    print -r -- '**Reproduction:**  ' && print -r -- ''
    print -r -- '**Impact:**  ' && print -r -- ''
    print -r -- '**Remediation:**  ' && print -r -- ''
    print -r -- '## Appendix' && print -r -- ''
    print -r -- '- Raw scans: `scans/`' && print -r -- '- Tools and versions:'
  } >| "$dir/report.md" || return 1
  print -r -- "created $dir"
  print -r -- '  TARGET      target and scope' && print -r -- '  report.md   finding skeleton' && print -r -- '  recon/ scans/ loot/ notes/ evidence/'
  print -r -- "next: eng use $name && cd \"\$ENG_DIR\" && direnv allow"
  print -r -- 'tip: `note "text"` appends to today; `scan <target>` archives nmap output'
}

# One-shot git housekeeping: registers this machine's repositories with the
# background maintenance timer (gc, commit-graph, prefetch). Runs once per user;
# `git maintenance stop` undoes it.
gitmaint() {
  if (( ! $+commands[git] )); then
    print -u2 -- 'gitmaint: git is not installed'
    return 1
  fi
  git maintenance start
}

# Extract by extension instead of remembering the tar flags.
extract() {
  local file=${1:?usage: extract <archive>}
  [[ -f $file ]] || { print -u2 -- "extract: not a file: $file"; return 1; }
  case $file in
    *.tar.bz2 | *.tbz2) tar xjf "$file" ;;
    *.tar.gz | *.tgz) tar xzf "$file" ;;
    *.tar.xz | *.txz) tar xJf "$file" ;;
    *.tar.zst) tar --zstd -xf "$file" ;;
    *.tar) tar xf "$file" ;;
    *.zip) unzip -q "$file" ;;
    *.7z) 7z x "$file" ;;
    *.rar) unrar x "$file" ;;
    *.gz) gunzip -k "$file" ;;
    *.xz) unxz -k "$file" ;;
    *.zst) zstd -d "$file" ;;
    *) print -u2 -- "extract: unknown archive type: $file"; return 1 ;;
  esac
}

# y: yazi that keeps the directory you navigated to. Yazi writes its final
# directory to --cwd-file, so leaving it deep inside a tree leaves the shell
# there instead of throwing the navigation away. Arguments are passed through:
# `y ~/Downloads` opens that folder.
y() {
  if (( ! $+commands[yazi] )); then
    print -u2 -- 'y: yazi is not installed'
    return 127
  fi
  local tmp dir
  tmp=$(mktemp -t archway-yazi.XXXXXX) || return 1
  yazi --cwd-file="$tmp" "$@"
  if [[ -s $tmp ]]; then
    dir=$(< "$tmp")
    [[ -d $dir ]] && builtin cd -- "$dir"
  fi
  rm -f -- "$tmp"
}
