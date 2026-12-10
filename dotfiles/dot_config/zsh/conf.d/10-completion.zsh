# SPDX-License-Identifier: GPL-3.0-or-later
# Completion: initialised once, cached, then augmented by carapace.

autoload -Uz compinit
# Reuse the dump when it exists: a full compinit costs ~200 ms on every shell.
# The dump is rebuilt after a zsh update (`$ZSH_VERSION` is part of the name)
# or when the cache directory is cleaned.
_archway_compdump="$ZSH_CACHE_DIR/zcompdump-$ZSH_VERSION"
if [[ -f $_archway_compdump ]]; then
  compinit -C -d "$_archway_compdump"
else
  compinit -d "$_archway_compdump"
fi
unset _archway_compdump

# No zsh menu: fzf-tab owns the picker. The menu would draw its own list
# underneath while fzf is open, and Tab selects the highlighted entry.
zstyle ':completion:*' menu no
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}' 'r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' group-name ''
# Plain text on purpose: fzf-tab reuses this description as its header line and
# shows prompt escapes verbatim, so `%F{blue}-- %d --%f` rendered as literal
# `%F{blue}-- files --%f`. fzf-tab colours the header itself.
zstyle ':completion:*:descriptions' format '-- %d --'
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "$ZSH_CACHE_DIR/zcompcache"
zstyle ':completion:*' rehash true

# Universal arg: press twice before the command.
autoload -Uz _sudo
zstyle ':completion:*:sudo:*' command-path /usr/local/sbin /usr/local/bin /usr/sbin /usr/bin

# carapace provides completions for hundreds of tools, but it returns
# candidates without the typed path prefix, so fzf-tab opens with a query like
# `dir/` and an empty list. Off by default for that reason; opt in with
# `export ARCHWAY_CARAPACE=1` when you want its completions more than the
# picker for path arguments.
if (( ${ARCHWAY_CARAPACE:-0} )) && (( $+commands[carapace] )); then
  source <(carapace _carapace zsh)
fi

# History search with the arrow keys stays substring-aware.
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
