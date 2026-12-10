# SPDX-License-Identifier: GPL-3.0-or-later
# Authorised-work helpers: wordlists, archived scans, notes, evidence and
# throwaway sandboxes.
#
# Rules for this file: nothing contacts a host unless you name the host in the
# command itself, nothing writes outside $ENG_DIR (or the data dir when no
# engagement is active), and every helper fails loudly instead of guessing.
# Offensive tooling lives in the lab container (see `lab`), never here.

# ------------------------------------------------------------------ paths ---

# SecLists ships to /usr/share/seclists on Arch; the other two cover a manual
# clone. Only the first directory that exists is exported.
if [[ -z ${WORDLISTS:-} ]]; then
  for _wl in \
    /usr/share/seclists \
    /usr/share/wordlists/seclists \
    "${XDG_DATA_HOME:-$HOME/.local/share}/wordlists/seclists"; do
    if [[ -d $_wl ]]; then
      export WORDLISTS=$_wl
      break
    fi
  done
  unset _wl
fi

# Fixed homes for crackers: potfiles, sessions and rule files never land in
# $HOME or in the current project by accident.
export HASHCAT_DIR=${HASHCAT_DIR:-"${XDG_DATA_HOME:-$HOME/.local/share}/hashcat"}
export JOHN_DIR=${JOHN_DIR:-"${XDG_DATA_HOME:-$HOME/.local/share}/john"}
export JOHN=${JOHN:-$JOHN_DIR}

# The active engagement: `eng <name>` exports ENG_DIR, or `eng use <name>` in a
# fresh shell. Everything below prefers it over the working directory.
_eng_dir() {
  if [[ -n ${ENG_DIR:-} && -d $ENG_DIR ]]; then
    print -r -- "$ENG_DIR"
    return 0
  fi
  return 1
}

# ------------------------------------------------------------------ scans ---

# Every scan is archived: an nmap run without -oA is evidence you cannot show
# later. `scan <target> [nmap args...]` writes scans/<target>-<stamp>.{nmap,gnmap,xml}
# into the engagement, or into ./scans when no engagement is active.
scan() {
  local target=${1:?usage: scan <target> [nmap options...]}
  shift
  if [[ $target == -* ]]; then
    print -u2 -- "scan: refusing a target that looks like an option: $target"
    return 2
  fi
  if (( ! $+commands[nmap] )); then
    print -u2 -- 'scan: nmap is not installed on the host; use the lab container'
    return 127
  fi
  local dir base stamp
  dir="$(_eng_dir || print -r -- "$PWD")/scans"
  mkdir -p -- "$dir" || return 1
  stamp=$(date +%Y%m%d-%H%M%S)
  base=${target//[^A-Za-z0-9._-]/_}
  print -r -- "scan: $dir/${base}-${stamp}.{nmap,gnmap,xml}"
  nmap "$@" -oA "$dir/${base}-${stamp}" -- "$target"
}

# ffuf wrapper with the same archiving rule, JSON output for later parsing.
fuzz() {
  local url=${1:?usage: fuzz <url> [ffuf options...]}
  shift
  if (( ! $+commands[ffuf] )); then
    print -u2 -- 'fuzz: ffuf is not installed on the host; use the lab container'
    return 127
  fi
  local dir stamp
  dir="$(_eng_dir || print -r -- "$PWD")/scans"
  mkdir -p -- "$dir" || return 1
  stamp=$(date +%Y%m%d-%H%M%S)
  ffuf -u "$url" -o "$dir/fuzz-${stamp}.json" -of json "$@"
}

# ------------------------------------------------------------------ notes ---

# `note "text"` appends a timestamped line to today's note. The applet owns the
# file layout so the CLI, the scratchpad and this helper cannot drift.
note() {
  if (( ! $# )); then
    print -u2 -- 'usage: note <text>'
    return 2
  fi
  if (( ! $+commands[archway] )); then
    print -u2 -- 'note: the archway command is not in PATH'
    return 127
  fi
  archway applet notes add "$*"
}

# Screenshot + annotate straight into evidence/ (engagement) or ./evidence.
# grim/slurp on Wayland; satty saves the annotated copy over the raw shot.
evidence() {
  local dir out
  if (( ! $+commands[grim] || ! $+commands[slurp] )); then
    print -u2 -- 'evidence: grim and slurp are required'
    return 127
  fi
  dir="$(_eng_dir || print -r -- "$PWD")/evidence"
  mkdir -p -- "$dir" || return 1
  out="$dir/$(date +%Y%m%d-%H%M%S).png"
  grim -g "$(slurp)" "$out" || return 1
  if (( $+commands[satty] )); then
    satty --filename "$out" --output-filename "$out" --copy-to-clipboard
  fi
  print -r -- "evidence: $out"
}

# ---------------------------------------------------------------- sandbox ---

# Run a downloaded binary or a PoC without letting it see $HOME or the network.
# The root filesystem is read-only; /tmp is private; the process dies with the
# shell. `jail -n` keeps the network, for tools that need to talk to a target.
jail() {
  if (( ! $+commands[bwrap] )); then
    print -u2 -- 'jail: bubblewrap is required (pacman -S bubblewrap)'
    return 127
  fi
  local -a net=()
  if [[ ${1:-} == -n ]]; then
    net=(--share-net)
    shift
  fi
  if (( ! $# )); then
    print -u2 -- 'usage: jail [-n] <command> [args...]'
    return 2
  fi
  bwrap \
    --ro-bind / / \
    --dev /dev \
    --proc /proc \
    --tmpfs /tmp \
    --tmpfs "$HOME" \
    --unshare-all "${net[@]}" \
    --die-with-parent \
    --new-session \
    -- "$@"
}

# ----------------------------------------------------------------- cracker ---

# hashcat with a potfile and session directory that survive between runs but
# stay out of every project tree.
hashcat() {
  if (( ! $+commands[hashcat] )); then
    print -u2 -- 'hashcat: not installed (it belongs in the lab container)'
    return 127
  fi
  mkdir -p -- "$HASHCAT_DIR/sessions" "$HASHCAT_DIR/hashes" 2> /dev/null
  command hashcat \
    --potfile-path "$HASHCAT_DIR/hashcat.potfile" \
    --session "$HASHCAT_DIR/sessions/session" \
    --restore-file-path "$HASHCAT_DIR/sessions/session.restore" \
    "$@"
}
