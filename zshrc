# ~/.zshrc — interactive zsh for macOS and Alma Linux
# Prefer ~/.zpath (shared with ~/.zprofile). Inline fallback if zpath is missing
# so a partial deploy cannot leave ~/.local/bin off PATH.

# ---------------------------------------------------------------------------
# OS detection
# ---------------------------------------------------------------------------
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)  OS=linux ;;
  *)      OS=other ;;
esac

# PATH + secrets
if [[ -f "$HOME/.zpath" ]]; then
  source "$HOME/.zpath"
else
  # Fallback — keep in sync with zpath
  _dotfiles_prepend_user_paths() {
    [[ -d "$HOME/.grok/bin" ]] && path=("$HOME/.grok/bin" $path)
    if [[ "$OS" == "macos" ]]; then
      local _pybin
      for _pybin in "$HOME"/Library/Python/*/bin(N); do
        path=("$_pybin" $path)
      done
    fi
    [[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)
    [[ -d "$HOME/bin" ]] && path=("$HOME/bin" $path)
  }
  _dotfiles_prepend_user_paths
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
  _dotfiles_prepend_user_paths
  unset -f _dotfiles_prepend_user_paths
  typeset -U path
  export PATH
  if [[ -f "$HOME/.config/dotfiles/secrets.env" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$HOME/.config/dotfiles/secrets.env"
    set +a
  fi
fi

# ---------------------------------------------------------------------------
# Interactive only past this point
# ---------------------------------------------------------------------------
[[ $- != *i* ]] && return

# ---------------------------------------------------------------------------
# History
# ---------------------------------------------------------------------------
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=5000
SAVEHIST=10000

setopt APPEND_HISTORY          # append, don't overwrite
setopt SHARE_HISTORY           # share across sessions
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE       # ignoreboth
setopt HIST_REDUCE_BLANKS
setopt EXTENDED_HISTORY        # store start time (+ elapsed) in $HISTFILE
setopt HIST_VERIFY             # edit history expansion before running
# Prefer timed append when available (records duration; conflicts with SHARE_HISTORY
# on some builds — SHARE_HISTORY stays on for multi-terminal sync).
# setopt INC_APPEND_HISTORY_TIME

# Timestamps on `history`. Alias beats the builtin; default is the full list
# (bare `fc -l` only shows the last 16). Examples: history | history -50
alias history='_dotfiles_history'
_dotfiles_history() {
  if (( $# == 0 )); then
    fc -li 1
  elif (( $# == 1 )) && [[ "$1" == -[[:digit:]]## ]]; then
    # history -50 → last 50 (negative fc offsets are flaky with SHARE_HISTORY)
    local n=${1#-} start
    start=$(( HISTCMD - n + 1 ))
    (( start < 1 )) && start=1
    fc -li "$start" "$HISTCMD"
  else
    fc -li "$@"
  fi
}

# ---------------------------------------------------------------------------
# Shell options (zsh equivalents of bash shopt)
# ---------------------------------------------------------------------------
setopt AUTO_CD                 # type a directory name to cd into it
setopt CDABLE_VARS             # was: shopt -s cdable_vars
setopt EXTENDED_GLOB           # richer globs (not identical to bash extglob)
setopt INTERACTIVE_COMMENTS
setopt PROMPT_SUBST
setopt NO_BEEP
# checkwinsize is automatic in zsh

# Vi mode on the command line (was: set -o vi)
bindkey -v
# Keep useful emacs-ish bindings in vi insert mode
bindkey '^R' history-incremental-search-backward
bindkey '^A' beginning-of-line
bindkey '^E' end-of-line
# Faster mode switch (default 0.4s feels sluggish)
export KEYTIMEOUT=1

# ---------------------------------------------------------------------------
# Completion
# ---------------------------------------------------------------------------
autoload -Uz compinit
compinit -u

zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' rehash true

# ---------------------------------------------------------------------------
# Prompt (same idea as the old bash PS1: user@host:path$)
# ---------------------------------------------------------------------------
autoload -Uz colors && colors

# Window title for xterm / tmux / screen
_set_title() {
  print -Pn "\e]0;%n@%m: %~\a"
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _set_title

PROMPT='%{$fg_bold[green]%}%n@%m%{$reset_color%}:%{$fg_bold[blue]%}%~%{$reset_color%}%# '
RPROMPT=''

# ---------------------------------------------------------------------------
# less / pager
# ---------------------------------------------------------------------------
if [[ -x /usr/bin/lesspipe ]]; then
  eval "$(SHELL=/bin/sh lesspipe)"
elif [[ -x /usr/bin/lesspipe.sh ]]; then
  eval "$(SHELL=/bin/sh lesspipe.sh)"
elif command -v lesspipe.sh >/dev/null 2>&1; then
  eval "$(SHELL=/bin/sh lesspipe.sh)"
fi

# ---------------------------------------------------------------------------
# ls / grep colors (dircolors on Linux; CLICOLOR on macOS)
# ---------------------------------------------------------------------------
if [[ "$OS" == "macos" ]]; then
  export CLICOLOR=1
  export LSCOLORS=ExFxBxDxCxegedabagacad
  alias ls='ls -G'
else
  if [[ -x /usr/bin/dircolors ]]; then
    if [[ -r ~/.dircolors ]]; then
      eval "$(dircolors -b ~/.dircolors)"
    else
      eval "$(dircolors -b)"
    fi
    alias ls='ls --color=auto'
  fi
fi

alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'

alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# ---------------------------------------------------------------------------
# Aliases & tools (path-agnostic where possible)
# ---------------------------------------------------------------------------
# alert: Linux desktop only (notify-send). No-op elsewhere.
if command -v notify-send >/dev/null 2>&1; then
  alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(fc -ln -1)"'
fi

[[ -f ~/.zsh_aliases ]] && source ~/.zsh_aliases

# Prefer nvim when available (avoid hard-coded /usr/bin paths)
if command -v nvim >/dev/null 2>&1; then
  alias vi='nvim'
  alias vim='nvim'
  alias neovim='nvim'
  export EDITOR='nvim'
  export VISUAL='nvim'
elif command -v vim >/dev/null 2>&1; then
  export EDITOR='vim'
  export VISUAL='vim'
fi

# Cursor Agent CLI is `agent` / `cursor-agent` (not `cursor` — that is the GUI app)
if command -v agent >/dev/null 2>&1; then
  alias cursor-agent-cli='agent'
fi

# Cheatsheet: `dothelp` / `cheat` [setup|shell|tmux|nvim|ai]
# ~/.local/bin first; else scripts/dothelp next to the linked nvim config.
_dotfiles_dothelp() {
  local -a candidates
  local s repo
  candidates=("$HOME/.local/bin/dothelp" "$HOME/dotfiles/scripts/dothelp")
  if [[ -L "$HOME/.config/nvim" ]]; then
    repo="$(cd "$(dirname "$(readlink "$HOME/.config/nvim")")" 2>/dev/null && pwd)"
    [[ -n "$repo" ]] && candidates+=("$repo/scripts/dothelp")
  fi
  # Common clone locations on Alma / servers
  candidates+=("$HOME/src/dotfiles/scripts/dothelp" "$HOME/sandbox/dotfiles-master/scripts/dothelp")
  for s in "${candidates[@]}"; do
    [[ -f "$s" ]] || continue
    [[ -x "$s" ]] || chmod +x "$s" 2>/dev/null || true
    "$s" "$@"
    return $?
  done
  print -u2 "dothelp: script missing (searched ~/.local/bin, ~/dotfiles, nvim symlink)."
  print -u2 "  Need scripts/dothelp + cheatsheet.txt in the repo, then: ./setup.sh --links && exec zsh"
  return 127
}
alias dothelp='_dotfiles_dothelp'
alias cheat='_dotfiles_dothelp'

# Prefer python3 without assuming a fixed path
if command -v python3 >/dev/null 2>&1; then
  alias python='python3'
fi
if command -v pip3 >/dev/null 2>&1; then
  alias pip='pip3'
fi

# Force 256-color when the outer TERM is limited (tmux also sets this properly)
alias tmux='tmux -2'

# ---------------------------------------------------------------------------
# Machine-local overrides (not in git)
# ---------------------------------------------------------------------------
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
