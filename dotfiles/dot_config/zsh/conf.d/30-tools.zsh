# SPDX-License-Identifier: GPL-3.0-or-later
# Interactive tools: fuzzy finding, history, navigation, prompt.
# Every integration is guarded so a missing binary never breaks the shell.

if (( $+commands[fzf] )); then
  [[ -r "$ARCHWAY_THEME_DIR/fzf.sh" ]] && source "$ARCHWAY_THEME_DIR/fzf.sh"
  # fzf's zsh script toggles the `zle` option, which fails in shells without a
  # terminal (`zsh -i -c`); only wire the widgets when there is one.
  [[ -t 0 ]] && source <(fzf --zsh)

  # fzf-tab: Tab completion in the fzf picker, loaded after compinit
  # (10-completion) and after fzf so the theme's colours apply. `menu no` stops
  # zsh from painting its own menu behind the picker.
  _archway_fzf_tab_loaded=0
  for _archway_fzf_tab in \
    /usr/share/zsh/plugins/fzf-tab-git/fzf-tab.zsh \
    /usr/share/zsh/plugins/fzf-tab/fzf-tab.zsh; do
    if [[ -r $_archway_fzf_tab ]]; then
      source "$_archway_fzf_tab"
      zstyle ':completion:*' menu no
      _archway_fzf_tab_loaded=1
      break
    fi
  done
  unset _archway_fzf_tab

  if (( _archway_fzf_tab_loaded )); then
    # fzf-tab runs fzf with an empty FZF_DEFAULT_OPTS by default, which drops
    # the theme palette and paints the prompt with fzf's built-in cyan. Let it
    # inherit the theme opts so the search prompt matches Ctrl-T and Alt-C, and
    # override the parts the pickers do not want.
    zstyle ':fzf-tab:*' use-fzf-default-opts yes
    # One header line at the top of the list naming what is being completed
    # (`Files`, `Directories`, `Commands`, …). It is hidden by default when
    # there is a single group, which is exactly when it is most needed.
    zstyle ':fzf-tab:*' single-group color header
    # No `·` before the description; it reads as a title on its own.
    zstyle ':fzf-tab:*' prefix ''
    # Header text only: leaving `group-colors` empty keeps the description line
    # from tinting the results, and the file colours keep coming from
    # `list-colors` (LS_COLORS). The magenta comes from fzf's `header` colour.
    zstyle ':fzf-tab:*' group-colors '' '' '' '' '' '' '' ''
    # Three panes (Search / Results / Preview) with the reference's borders and
    # pointer. Colours are ANSI names, so the active theme decides the hue.
    zstyle ':fzf-tab:*' fzf-flags --style=full --layout=reverse --height=90% --pointer '>' --gutter ' ' \
      --prompt '> ' --info=hidden --border=none \
      --header-first --color 'header:#FF2E9F:bold,header-border:#FF2E9F' \
      --color 'pointer:green:bold,bg+:-1:,fg+:green:bold,info:blue:bold,marker:yellow:bold,hl:gray:bold,hl+:gray:bold' \
      --input-label ' Search ' --color 'input-border:blue,input-label:blue:bold' \
      --list-label ' Results ' --color 'list-border:green,list-label:green:bold' \
      --preview-label ' Preview ' --preview-label-pos '27:bottom' --color 'preview-border:magenta,preview-label:magenta:bold'
    # Preview for every completion, not only `cd`/`eza`/`bat`: `ls dir/`,
    # `nvim dir/`, `vi`, `nano`, `cat` and friends all get a directory tree or a
    # file preview. The snippet runs in a fresh zsh, so it stays inline instead
    # of calling a shell function. fzf-tab exports `$realpath` and `$word`.
    zstyle ':fzf-tab:complete:*:*' fzf-preview '
      target=${realpath:-$word}
      if [[ -d $target ]] && command -v eza >/dev/null; then
        eza --tree --level=2 --icons=always --color=always -- "$target"
      elif [[ -f $target ]] && command -v bat >/dev/null; then
        root=$(git -C "${target:h}" rev-parse --show-toplevel 2>/dev/null)
        if [[ -n $root ]]; then
          st=$(git -C "$root" status --porcelain -- "$target" 2>/dev/null | head -n 1)
          if [[ -n $st ]]; then
            printf "\033[33m%s\033[0m\n\n" "${st[1,2]}"
            git -C "$root" diff HEAD --color=always -- "$target" 2>/dev/null
            printf "\n"
          fi
          # Inside a repository, bat marks the changed lines in its gutter too.
          bat --style=numbers,changes --color=always --line-range=:80 -- "$target"
        else
          bat --style=numbers --color=always --line-range=:80 -- "$target"
        fi
      fi'
    # `ls` is an alias for eza, so an `eza` rule would win over the generic
    # preview and hide the file content; only `cd` gets the listing override.
    if (( $+commands[eza] )); then
      zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --icons=always --color=always -a $realpath'
    fi
    if (( $+commands[bat] )); then
      zstyle ':fzf-tab:complete:bat:*' fzf-preview 'bat --color=always $realpath'
    fi
    zstyle ':fzf-tab:*' fzf-bindings 'space:accept'
    zstyle ':fzf-tab:*' accept-line enter
  fi
  unset _archway_fzf_tab_loaded
fi

if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh --cmd cd)"
fi

if (( $+commands[direnv] )); then
  eval "$(direnv hook zsh)"
fi

if (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi

# sheldon manages plugins declaratively (~/.config/sheldon/plugins.toml).
# Only call it when that file exists: a bare sheldon binary prints a config
# lock error on every shell and would hide the distro fallback below.
if (( $+commands[sheldon] )) && [[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/sheldon/plugins.toml" ]]; then
  eval "$(sheldon source)"
else
  # Fallback: distribution packages, loaded lazily enough to stay under 100 ms.
  [[ -r /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]] &&
    source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
  [[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
    source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

# Edit the command line in Neovim.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# Last word on key bindings. fzf loads before atuin and binds Ctrl-R in every
# keymap; sheldon may add more. Atuin is initialised here so Ctrl-R opens its
# picker in insert, command and emacs modes; command mode uses Atuin's
# vim-normal navigation and keeps redo on Ctrl-X Ctrl-R. `_archway_atuin_init`
# also restores vim's `/` search, which atuin would otherwise replace.
if (( $+functions[_archway_keymap_finalize] )); then
  _archway_keymap_finalize
fi
