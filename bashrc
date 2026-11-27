# Bash fallback (Alma/SSH often still start bash until chsh → zsh).
# Load PATH + API keys even for non-interactive bash so grok/agent see them.

[[ -d "$HOME/bin" ]] && PATH="$HOME/bin:$PATH"
[[ -d "$HOME/.local/bin" ]] && PATH="$HOME/.local/bin:$PATH"
[[ -d "$HOME/.grok/bin" ]] && PATH="$HOME/.grok/bin:$PATH"
export PATH

# Same file as zsh (~/.zpath); written by ./setup.sh --keys
if [[ -f "$HOME/.config/dotfiles/secrets.env" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "$HOME/.config/dotfiles/secrets.env"
  set +a
fi

# Non-interactive: stop here (scripts still get PATH + keys above)
case $- in
  *i*) ;;
  *) return ;;
esac

echo "Note: this environment is configured for zsh. Run: exec zsh" >&2

# Minimal history so bash is usable if zsh is unavailable
HISTCONTROL=ignoreboth
HISTSIZE=1000
HISTFILESIZE=2000
HISTTIMEFORMAT='%Y-%m-%d %H:%M  '
shopt -s histappend 2>/dev/null || true

if command -v nvim >/dev/null 2>&1; then
  export EDITOR=nvim
elif command -v vim >/dev/null 2>&1; then
  export EDITOR=vim
fi

# Cheatsheet (same fallbacks as zshrc — Alma often stays on bash)
dothelp() {
  local s repo
  for s in "$HOME/.local/bin/dothelp" "$HOME/dotfiles/scripts/dothelp"; do
    if [[ -f "$s" ]]; then
      [[ -x "$s" ]] || chmod +x "$s" 2>/dev/null || true
      "$s" "$@"
      return $?
    fi
  done
  if [[ -L "$HOME/.config/nvim" ]]; then
    repo="$(cd "$(dirname "$(readlink "$HOME/.config/nvim")")" && pwd)"
    s="${repo}/scripts/dothelp"
    if [[ -f "$s" ]]; then
      [[ -x "$s" ]] || chmod +x "$s" 2>/dev/null || true
      "$s" "$@"
      return $?
    fi
  fi
  echo "dothelp: not found — pull latest repo, then: ./setup.sh --links" >&2
  return 127
}
alias cheat='dothelp'
