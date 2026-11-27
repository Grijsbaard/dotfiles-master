# ~/.zprofile — login shells (macOS Terminal/iTerm usually start login shells).
# /etc/zprofile runs path_helper first and resets PATH; we fix PATH here.

if [[ -f "$HOME/.zpath" ]]; then
  source "$HOME/.zpath"
else
  # Minimal fallback if zpath was not linked yet
  [[ -d "$HOME/.local/bin" ]] && path=("$HOME/.local/bin" $path)
  [[ -d "$HOME/.grok/bin" ]] && path=("$HOME/.grok/bin" $path)
  [[ -d "$HOME/bin" ]] && path=("$HOME/bin" $path)
  typeset -U path
  export PATH
  if [[ -f "$HOME/.config/dotfiles/secrets.env" ]]; then
    set -a
    # shellcheck disable=SC1090
    source "$HOME/.config/dotfiles/secrets.env"
    set +a
  fi
fi
