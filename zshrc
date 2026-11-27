# ~/.zshrc — interactive zsh for macOS and Alma Linux
# Converted from bashrc; keep login/env setup in ~/.zprofile if needed.

# ---------------------------------------------------------------------------
# OS detection
# ---------------------------------------------------------------------------
case "$(uname -s)" in
  Darwin) OS=macos ;;
  Linux)  OS=linux ;;
  *)      OS=other ;;
esac

# ---------------------------------------------------------------------------
# PATH + secrets (before interactive gate so scripts/subshells can use them)
# ---------------------------------------------------------------------------
# User-local first (dotfiles --packages, pip --user, Cursor agent, etc.).
# Optional Homebrew is loaded after, then user-local is re-prepended so a
# shared brew prefix never shadows per-user installs on multi-user Macs.
[[ -d "$HOME/bin" ]] && path=("$HOME/bin" $path)
[[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)
[[ -d "$HOME/.grok/bin" ]] && path=("$HOME/.grok/bin" $path)
# macOS Apple CLT python: pip --user scripts land here
if [[ "$OS" == "macos" ]]; then
  for _pybin in "$HOME"/Library/Python/*/bin(N); do
    path=("$_pybin" $path)
  done
  unset _pybin
fi

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

[[ -d "$HOME/bin" ]] && path=("$HOME/bin" $path)
[[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)
[[ -d "$HOME/.grok/bin" ]] && path=("$HOME/.grok/bin" $path)
if [[ "$OS" == "macos" ]]; then
  for _pybin in "$HOME"/Library/Python/*/bin(N); do
    path=("$_pybin" $path)
  done
  unset _pybin
fi

typeset -U path
export PATH

# API keys from ./setup.sh --keys  (mode 600; never commit)
if [[ -f "$HOME/.config/dotfiles/secrets.env" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "$HOME/.config/dotfiles/secrets.env"
  set +a
fi

# ---------------------------------------------------------------------------
# Interactive only past this point
# ---------------------------------------------------------------------------
[[ $- != *i* ]] && return

# ---------------------------------------------------------------------------
# History (zsh equivalents of HISTCONTROL / histappend / HISTTIMEFORMAT)
# ---------------------------------------------------------------------------
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=5000
SAVEHIST=10000

setopt APPEND_HISTORY          # append, don't overwrite
setopt SHARE_HISTORY           # share across sessions (like histappend + continuous write)
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE       # ignoreboth
setopt HIST_REDUCE_BLANKS
setopt EXTENDED_HISTORY        # timestamps in history file
setopt HIST_VERIFY             # edit history expansion before running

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
  eval "$(SHELL=/bin/sh /usr/bin/lesspipe.sh)"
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

# Prefer nvim when available (avoid hard-coded /usr/bin paths — Homebrew differs)
if command -v nvim >/dev/null 2>&1; then
  alias vi='nvim'
  alias vim='nvim'
  export EDITOR='nvim'
  export VISUAL='nvim'
elif command -v vim >/dev/null 2>&1; then
  export EDITOR='vim'
  export VISUAL='vim'
fi

# Prefer python3 without assuming a fixed path
if command -v python3 >/dev/null 2>&1; then
  alias python='python3'
fi
if command -v pip3 >/dev/null 2>&1; then
  alias pip='pip3'
fi

# Force 256-color when the outer TERM is limited (tmux also sets this properly)
alias tmux='tmux -2'

# Qt4 paths are obsolete on modern macOS/Alma; left out intentionally.
# DEBUGGER_PATH / Anaconda: set in ~/.zshrc.local if you still need them.

# ---------------------------------------------------------------------------
# Machine-local overrides (not in git)
# ---------------------------------------------------------------------------
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
