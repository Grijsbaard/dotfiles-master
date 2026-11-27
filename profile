# ~/.profile — login shells that are not zsh (common on Alma SSH → bash).
# Keep this POSIX-ish. zsh login uses ~/.zprofile instead.

# PATH for user-local tools (nvim, grok, cursor-agent, …)
if [ -d "$HOME/bin" ]; then
  PATH="$HOME/bin:$PATH"
fi
if [ -d "$HOME/.local/bin" ]; then
  PATH="$HOME/.local/bin:$PATH"
fi
if [ -d "$HOME/.grok/bin" ]; then
  PATH="$HOME/.grok/bin:$PATH"
fi
export PATH

# API keys from ./setup.sh --keys
if [ -f "$HOME/.config/dotfiles/secrets.env" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$HOME/.config/dotfiles/secrets.env"
  set +a
fi

# Interactive bash login: pull in bashrc (PATH/secrets already loaded; ok to re-source)
if [ -n "${BASH_VERSION:-}" ] && [ -f "$HOME/.bashrc" ]; then
  . "$HOME/.bashrc"
fi
