# Legacy bash entrypoint — primary interactive shell is zsh (see zshrc).
# If you land in bash (scripts, recovery), keep a minimal interactive setup.

case $- in
  *i*) ;;
  *) return ;;
esac

echo "Note: this environment is configured for zsh. Run: exec zsh" >&2

# Minimal history so bash is usable if zsh is unavailable
HISTCONTROL=ignoreboth
HISTSIZE=1000
HISTFILESIZE=2000
shopt -s histappend 2>/dev/null || true

[[ -d "$HOME/bin" ]] && PATH="$HOME/bin:$PATH"
[[ -d "$HOME/.local/bin" ]] && PATH="$HOME/.local/bin:$PATH"
export PATH

if command -v nvim >/dev/null 2>&1; then
  export EDITOR=nvim
elif command -v vim >/dev/null 2>&1; then
  export EDITOR=vim
fi
