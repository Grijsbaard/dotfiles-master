#!/usr/bin/env bash
# Phased bootstrap for macOS and Alma Linux (RHEL-like).
#
#   ./setup.sh                 # links only (default, idempotent)
#   ./setup.sh --packages      # OS deps (brew / dnf)
#   ./setup.sh --ai            # grok + Cursor agent + aider
#   ./setup.sh --keys          # prompt / refresh xAI + Cursor API keys
#   ./setup.sh --nvim          # headless lazy.nvim plugin sync
#   ./setup.sh --all           # packages → ai → links → keys → nvim
#   ./setup.sh --help

set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
olddir="${HOME}/dotfiles_old"
secrets_dir="${HOME}/.config/dotfiles"
secrets_file="${secrets_dir}/secrets.env"
dot_files=(zshrc gitignore tmux.conf)

DO_LINKS=0
DO_PACKAGES=0
DO_AI=0
DO_KEYS=0
DO_NVIM=0

usage() {
  cat <<'EOF'
Phased bootstrap for macOS and Alma Linux (RHEL-like).

  ./setup.sh                 links only (default, idempotent)
  ./setup.sh --packages      install OS deps (brew / dnf)
  ./setup.sh --ai            install grok, Cursor agent CLI, aider
  ./setup.sh --keys          prompt for / refresh xAI + Cursor API keys
  ./setup.sh --nvim          headless lazy.nvim plugin sync
  ./setup.sh --all           packages → ai → links → keys → nvim
  ./setup.sh --help

Environment:
  SKIP_PACKAGES=1            skip packages even with --all
  SKIP_KEYS=1                skip key prompts even with --all
  XAI_API_KEY / CURSOR_API_KEY
                             if already set in the environment, --keys
                             offers to keep them (Enter) or replace
EOF
}

log()  { printf '==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

detect_os() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    Linux)
      if [[ -f /etc/almalinux-release ]] || [[ -f /etc/redhat-release ]]; then
        echo alma
      else
        echo linux
      fi
      ;;
    *) echo other ;;
  esac
}

already_linked() {
  local link="$1" want="$2"
  [[ -L "${link}" ]] || return 1
  local have
  have="$(readlink "${link}")"
  [[ "${have}" == "${want}" ]]
}

backup_path() {
  local src="$1"
  local name="$2"
  [[ -e "${src}" || -L "${src}" ]] || return 0
  mkdir -p "${olddir}"
  log "Backing up ${src} → ${olddir}/${name}"
  if [[ -e "${olddir}/${name}" ]]; then
    mv "${src}" "${olddir}/${name}.bak.$(date +%s)"
  else
    mv "${src}" "${olddir}/${name}"
  fi
}

link_one() {
  local target="$1" link="$2" name="$3"
  if already_linked "${link}" "${target}"; then
    log "OK ${link}"
    return 0
  fi
  backup_path "${link}" "${name}"
  mkdir -p "$(dirname "${link}")"
  ln -s "${target}" "${link}"
  log "Linked ${link} → ${target}"
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

# Load existing secrets into the environment (for refresh prompts).
load_secrets_file() {
  [[ -f "${secrets_file}" ]] || return 0
  # shellcheck disable=SC1090
  set -a
  # shellcheck disable=SC1090
  source "${secrets_file}"
  set +a
}

mask_key() {
  local k="${1:-}"
  local n=${#k}
  if (( n <= 8 )); then
    printf '(set, %d chars)' "$n"
  else
    printf '%s…%s' "${k:0:4}" "${k: -4}"
  fi
}

# ---------------------------------------------------------------------------
# Phase: packages
# ---------------------------------------------------------------------------
phase_packages() {
  local os="$1"
  log "Phase: packages (${os})"

  case "${os}" in
    macos)
      have_cmd brew || die "Homebrew not found — https://brew.sh  (or skip with links-only)"
      local pkg
      for pkg in tmux neovim ripgrep fd git curl python3; do
        if brew list "${pkg}" >/dev/null 2>&1; then
          log "brew: ${pkg} already installed"
        else
          brew install "${pkg}"
        fi
      done
      ;;
    alma|linux)
      local -a pkgs=(tmux neovim zsh git ripgrep curl python3 python3-pip)
      if have_cmd dnf; then
        pkgs+=(fd-find)
        sudo dnf install -y "${pkgs[@]}"
      elif have_cmd yum; then
        sudo yum install -y "${pkgs[@]}"
      else
        die "No dnf/yum found — install base packages manually"
      fi
      if have_cmd fdfind && ! have_cmd fd; then
        mkdir -p "${HOME}/bin"
        ln -sfn "$(command -v fdfind)" "${HOME}/bin/fd"
        log "Linked ~/bin/fd → fdfind (Telescope expects 'fd')"
      fi
      ;;
    *)
      die "Unknown OS — install base packages yourself"
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Phase: AI CLIs (grok, Cursor agent, aider)
# ---------------------------------------------------------------------------
phase_ai() {
  log "Phase: AI tools (grok, Cursor agent, aider)"
  have_cmd curl || die "curl is required"
  have_cmd git || die "git is required"

  # --- grok (xAI CLI) -------------------------------------------------------
  if have_cmd grok || [[ -x "${HOME}/.grok/bin/grok" ]]; then
    log "grok: already installed"
  else
    log "grok: installing via https://x.ai/cli/install.sh"
    curl -fsSL https://x.ai/cli/install.sh | bash
  fi

  # --- Cursor Agent CLI (`agent` / `cursor-agent`) --------------------------
  if have_cmd agent || have_cmd cursor-agent || [[ -x "${HOME}/.local/bin/agent" ]]; then
    log "Cursor agent: already installed"
  else
    log "Cursor agent: installing via https://cursor.com/install"
    curl -fsS https://cursor.com/install | bash
  fi

  # --- aider ----------------------------------------------------------------
  if have_cmd aider || [[ -x "${HOME}/.local/bin/aider" ]]; then
    log "aider: already installed"
  else
    have_cmd python3 || die "python3 is required for aider — run ./setup.sh --packages"
    log "aider: installing via aider-install"
    python3 -m pip install --user -U aider-install
    # Ensure user pip scripts are visible for this session
    export PATH="${HOME}/.local/bin:${PATH}"
    if have_cmd aider-install; then
      aider-install
    else
      python3 -m aider_install 2>/dev/null || "${HOME}/.local/bin/aider-install"
    fi
  fi

  log "AI tools phase finished"
  log "  grok          → ~/.grok/bin (also on PATH via zshrc)"
  log "  agent         → ~/.local/bin/agent  (Cursor Agent CLI)"
  log "  cursor-agent  → ~/.local/bin/cursor-agent"
  log "  aider         → ~/.local/bin/aider"
}

# ---------------------------------------------------------------------------
# Phase: API keys
# ---------------------------------------------------------------------------
prompt_key() {
  # $1=VAR_NAME  $2=human label  $3=docs URL
  local var="$1" label="$2" docs="$3"
  local current="${!var:-}"
  local input=""

  printf '\n'
  log "${label}"
  printf '    Docs: %s\n' "${docs}"
  if [[ -n "${current}" ]]; then
    printf '    Current: %s\n' "$(mask_key "${current}")"
  fi

  if [[ ! -t 0 ]]; then
    if [[ -n "${current}" ]]; then
      log "No TTY — keeping existing ${var}"
    else
      warn "No TTY — ${var} unset; edit ${secrets_file} or re-run ./setup.sh --keys in a terminal"
    fi
    return 0
  fi

  if [[ -n "${current}" ]]; then
    printf '    Enter new key (or press Enter to keep): '
  else
    printf '    Enter key (or press Enter to skip): '
  fi
  stty -echo
  IFS= read -r input || true
  stty echo
  printf '\n'

  if [[ -z "${input}" ]]; then
    if [[ -n "${current}" ]]; then
      log "Keeping existing ${var}"
    else
      log "Skipping ${var}"
    fi
    return 0
  fi

  printf -v "${var}" '%s' "${input}"
  export "${var}"
  log "Updated ${var}"
}

write_secrets_file() {
  mkdir -p "${secrets_dir}"
  local tmp
  tmp="$(mktemp "${secrets_dir}/.secrets.XXXXXX")"
  chmod 600 "${tmp}"
  cat >"${tmp}" <<EOF
# Generated by setup.sh — do not commit. chmod 600.
# Refresh anytime:  ./setup.sh --keys
# Sourced by ~/.zshrc

EOF
  if [[ -n "${XAI_API_KEY:-}" ]]; then
    printf "export XAI_API_KEY=%q\n" "${XAI_API_KEY}" >>"${tmp}"
  fi
  if [[ -n "${CURSOR_API_KEY:-}" ]]; then
    printf "export CURSOR_API_KEY=%q\n" "${CURSOR_API_KEY}" >>"${tmp}"
  fi
  mv -f "${tmp}" "${secrets_file}"
  chmod 600 "${secrets_file}"
  log "Wrote ${secrets_file} (mode 600)"
}

phase_keys() {
  log "Phase: API keys → ${secrets_file}"
  load_secrets_file

  if [[ ! -t 0 && -z "${XAI_API_KEY:-}" && -z "${CURSOR_API_KEY:-}" ]]; then
    warn "Non-interactive session with no keys in the environment — skipping prompts"
    warn "Run ./setup.sh --keys from a terminal, or edit ${secrets_file}"
    return 0
  fi

  prompt_key XAI_API_KEY \
    "xAI API key (Grok CLI + aider xai/* models)" \
    "https://console.x.ai/"

  prompt_key CURSOR_API_KEY \
    "Cursor API key (Cursor Agent CLI)" \
    "https://cursor.com/dashboard?tab=api-keys"

  if [[ -z "${XAI_API_KEY:-}" && -z "${CURSOR_API_KEY:-}" ]]; then
    warn "No keys set — ${secrets_file} not written"
    return 0
  fi

  write_secrets_file
}

# ---------------------------------------------------------------------------
# Phase: links
# ---------------------------------------------------------------------------
phase_links() {
  log "Phase: links"

  mkdir -p "${olddir}"

  local legacy
  for legacy in bashrc vimrc vim; do
    if [[ -L "${HOME}/.${legacy}" ]]; then
      local target
      target="$(readlink "${HOME}/.${legacy}" || true)"
      if [[ "${target}" == "${dir}/${legacy}" || "${target}" == *"dotfiles"* ]]; then
        backup_path "${HOME}/.${legacy}" "${legacy}"
      fi
    fi
  done

  local file
  for file in "${dot_files[@]}"; do
    link_one "${dir}/${file}" "${HOME}/.${file}" "${file}"
  done

  link_one "${dir}/nvim" "${HOME}/.config/nvim" "nvim"

  if have_cmd git; then
    local current
    current="$(git config --global --get core.excludesFile || true)"
    if [[ -z "${current}" ]]; then
      git config --global core.excludesFile "${HOME}/.gitignore"
      log "Set git core.excludesFile → ~/.gitignore"
    fi
  fi
}

# ---------------------------------------------------------------------------
# Phase: nvim
# ---------------------------------------------------------------------------
phase_nvim() {
  log "Phase: nvim plugin sync"

  have_cmd git || die "git is required (lazy.nvim clones plugins)"
  have_cmd nvim || die "nvim not on PATH — run ./setup.sh --packages first"

  if ! already_linked "${HOME}/.config/nvim" "${dir}/nvim"; then
    warn "~/.config/nvim is not linked to this repo; linking now"
    link_one "${dir}/nvim" "${HOME}/.config/nvim" "nvim"
  fi

  nvim --headless "+Lazy! sync" "+qa"
  log "lazy.nvim sync finished (Mason installs language servers on first LSP use)"
}

nudge_shell() {
  if ! have_cmd zsh; then
    warn "zsh not installed — run ./setup.sh --packages"
    return
  fi
  local zsh_path
  zsh_path="$(command -v zsh)"
  if [[ "${SHELL}" != "${zsh_path}" ]]; then
    log "Login shell is ${SHELL}. To switch:  chsh -s ${zsh_path}"
    if ! grep -q "^${zsh_path}\$" /etc/shells 2>/dev/null; then
      warn "Add ${zsh_path} to /etc/shells before chsh if needed"
    fi
  fi
}

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if [[ $# -eq 0 ]]; then
  DO_LINKS=1
else
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --links)    DO_LINKS=1 ;;
      --packages) DO_PACKAGES=1 ;;
      --ai)       DO_AI=1 ;;
      --keys)     DO_KEYS=1 ;;
      --nvim)     DO_NVIM=1 ;;
      --all)
        DO_PACKAGES=1
        DO_AI=1
        DO_LINKS=1
        DO_KEYS=1
        DO_NVIM=1
        ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown option: $1 (try --help)" ;;
    esac
    shift
  done
fi

if [[ "${SKIP_PACKAGES:-0}" == "1" ]]; then
  DO_PACKAGES=0
fi
if [[ "${SKIP_KEYS:-0}" == "1" ]]; then
  DO_KEYS=0
fi

OS="$(detect_os)"
log "OS family: ${OS}"
log "Repo: ${dir}"

# Order: packages → ai → links → keys → nvim
[[ "${DO_PACKAGES}" -eq 1 ]] && phase_packages "${OS}"
[[ "${DO_AI}" -eq 1 ]]       && phase_ai
[[ "${DO_LINKS}" -eq 1 ]]    && phase_links
[[ "${DO_KEYS}" -eq 1 ]]     && phase_keys
[[ "${DO_NVIM}" -eq 1 ]]     && phase_nvim

nudge_shell

log "Done."
[[ "${DO_LINKS}" -eq 1 ]] && log "Reload shell: exec zsh   |  local overrides: ~/.zshrc.local"
[[ "${DO_KEYS}" -eq 1 ]] && log "Keys file: ${secrets_file} — refresh with ./setup.sh --keys"
[[ "${DO_AI}" -eq 1 ]] && log "Try: grok | agent | aider --model xai/grok-4"
[[ "${DO_NVIM}" -eq 0 && "${DO_LINKS}" -eq 1 && "${DO_AI}" -eq 0 ]] && \
  log "Next: ./setup.sh --ai && ./setup.sh --keys && ./setup.sh --nvim"
