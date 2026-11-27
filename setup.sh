#!/usr/bin/env bash
# Phased bootstrap for macOS and Alma Linux (RHEL-like).
#
#   ./setup.sh                 # links only (default, idempotent)
#   ./setup.sh --packages      # user-local bins (macOS) / dnf (Alma)
#   ./setup.sh --ai            # grok + Cursor agent + aider
#   ./setup.sh --keys          # prompt / refresh xAI + Cursor API keys
#   ./setup.sh --nvim          # headless lazy.nvim plugin sync
#   ./setup.sh --all           # packages → ai → links → keys → nvim
#   ./setup.sh --backup        # snapshot home configs only
#   ./setup.sh --revert        # undo bootstrap using latest snapshot
#   ./setup.sh --help

set -euo pipefail

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
olddir="${HOME}/dotfiles_old"
secrets_dir="${HOME}/.config/dotfiles"
secrets_file="${secrets_dir}/secrets.env"
backup_root="${secrets_dir}/backups"
backup_latest="${backup_root}/latest"
local_prefix="${HOME}/.local"
local_bin="${local_prefix}/bin"
local_opt="${local_prefix}/opt"
download_cache="${HOME}/.cache/dotfiles/downloads"
# zsh primary; bashrc + profile so Alma/SSH bash login still gets PATH + API keys
dot_files=(zshrc zprofile zpath gitignore tmux.conf bashrc profile)

# Home paths we may link or replace (relative to $HOME, leading dot kept).
managed_home_paths=(
  .zshrc
  .zprofile
  .zpath
  .tmux.conf
  .gitignore
  .bashrc
  .profile
  .vimrc
  .config/nvim
)

DO_LINKS=0
DO_PACKAGES=0
DO_AI=0
DO_KEYS=0
DO_NVIM=0
DO_BACKUP=0
DO_REVERT=0
REVERT_FROM=""
BACKUP_TAKEN=0

usage() {
  cat <<'EOF'
Phased bootstrap for macOS and Alma Linux (RHEL-like).

  ./setup.sh                 links only (default, idempotent)
  ./setup.sh --packages      deps (macOS/Alma: ~/.local nvim; Alma also dnf)
  ./setup.sh --ai            install grok, Cursor agent CLI, aider
  ./setup.sh --keys          prompt for / refresh xAI + Cursor API keys
  ./setup.sh --nvim          headless lazy.nvim plugin sync
  ./setup.sh --all           packages → ai → links → keys → nvim
  ./setup.sh --backup        snapshot home configs (also runs automatically
                             before any mutating phase)
  ./setup.sh --revert        remove managed installs + restore latest snapshot
  ./setup.sh --revert DIR    restore from a specific backup directory
  ./setup.sh --help

Environment:
  SKIP_PACKAGES=1            skip packages even with --all
  SKIP_KEYS=1                skip key prompts even with --all
  SKIP_BACKUP=1              do not auto-snapshot before mutating phases
  FORCE_PACKAGES=1           re-download user-local binaries (nvim, …)
  XAI_API_KEY / CURSOR_API_KEY
                             if already set in the environment, --keys
                             offers to keep them (Enter) or replace

Backups live in ~/.config/dotfiles/backups/<timestamp>/
(latest → ~/.config/dotfiles/backups/latest).

--revert does NOT remove Alma/RHEL packages installed via dnf/yum.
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
# User-local binary helpers (macOS — no Homebrew)
# ---------------------------------------------------------------------------
cpu_arch() {
  case "$(uname -m)" in
    arm64|aarch64) echo arm64 ;;
    x86_64|amd64)  echo x86_64 ;;
    *) die "unsupported CPU arch: $(uname -m)" ;;
  esac
}

# Rust release triples use aarch64, not arm64.
rust_arch() {
  case "$(cpu_arch)" in
    arm64)  echo aarch64 ;;
    x86_64) echo x86_64 ;;
  esac
}

ensure_local_dirs() {
  mkdir -p "${local_bin}" "${local_opt}" "${download_cache}"
  export PATH="${local_bin}:${PATH}"
}

local_bin_ready() {
  # True if ~/.local/bin/<cmd> exists and FORCE_PACKAGES is not set.
  local cmd="$1"
  [[ "${FORCE_PACKAGES:-0}" == "1" ]] && return 1
  [[ -x "${local_bin}/${cmd}" ]]
}

download_file() {
  local url="$1" dest="$2"
  have_cmd curl || die "curl is required to download ${url}"
  log "Downloading $(basename "${dest}")"
  curl -fL --retry 3 --retry-delay 1 -o "${dest}.partial" "${url}"
  mv -f "${dest}.partial" "${dest}"
}

# Resolve latest GitHub release tag (needs python3). Falls back to $2.
github_latest_tag() {
  local repo="$1" fallback="${2:-}"
  local tag=""
  if have_cmd python3; then
    tag="$(
      python3 - "${repo}" <<'PY' 2>/dev/null || true
import json, sys, urllib.request
repo = sys.argv[1]
req = urllib.request.Request(
    f"https://api.github.com/repos/{repo}/releases/latest",
    headers={"User-Agent": "dotfiles-setup", "Accept": "application/vnd.github+json"},
)
with urllib.request.urlopen(req, timeout=30) as resp:
    print(json.load(resp)["tag_name"])
PY
    )" || true
  fi
  if [[ -z "${tag}" ]]; then
    [[ -n "${fallback}" ]] || die "could not resolve latest release for ${repo}"
    warn "GitHub API unavailable — using pinned ${repo}@${fallback}"
    tag="${fallback}"
  fi
  printf '%s' "${tag}"
}

strip_v() {
  local t="$1"
  printf '%s' "${t#v}"
}

install_symlink() {
  local target="$1" link="$2"
  ln -sfn "${target}" "${link}"
  log "Linked ${link} → ${target}"
}

# Extract a single-binary tarball (tmux, or find named bin inside).
install_github_tarball_bin() {
  # $1=cmd  $2=url  $3=optional path-to-bin-inside-extract (default: find $cmd)
  local cmd="$1" url="$2" inner="${3:-}"
  local archive="${download_cache}/${cmd}-$(cpu_arch).tar.gz"
  local stage="${download_cache}/${cmd}-extract"

  download_file "${url}" "${archive}"
  rm -rf "${stage}"
  mkdir -p "${stage}"
  tar -xzf "${archive}" -C "${stage}"

  local src=""
  if [[ -n "${inner}" && -f "${stage}/${inner}" ]]; then
    src="${stage}/${inner}"
  else
    src="$(find "${stage}" -type f -name "${cmd}" | head -n1 || true)"
  fi
  [[ -n "${src}" && -f "${src}" ]] || die "could not find ${cmd} inside ${url}"

  install -m 755 "${src}" "${local_bin}/${cmd}"
  # Drop macOS quarantine if present (curl usually avoids it; browser downloads don't)
  if have_cmd xattr; then
    xattr -d com.apple.quarantine "${local_bin}/${cmd}" 2>/dev/null || true
  fi
  log "Installed ${local_bin}/${cmd}"
  rm -rf "${stage}"
}

install_nvim_macos() {
  if local_bin_ready nvim; then
    log "nvim: ${local_bin}/nvim already present"
    return 0
  fi
  local arch
  arch="$(cpu_arch)"
  local asset="nvim-macos-${arch}.tar.gz"
  local url="https://github.com/neovim/neovim/releases/download/stable/${asset}"
  local archive="${download_cache}/${asset}"
  local stage="${download_cache}/nvim-extract"

  download_file "${url}" "${archive}"
  if have_cmd xattr; then
    xattr -c "${archive}" 2>/dev/null || true
  fi
  rm -rf "${stage}"
  mkdir -p "${stage}"
  tar -xzf "${archive}" -C "${stage}"

  local extracted
  extracted="$(find "${stage}" -maxdepth 1 -type d -name 'nvim-macos-*' | head -n1 || true)"
  [[ -n "${extracted}" ]] || die "unexpected neovim archive layout"
  [[ -x "${extracted}/bin/nvim" ]] || die "nvim binary missing from archive"

  rm -rf "${local_opt}/nvim"
  mkdir -p "${local_opt}"
  mv "${extracted}" "${local_opt}/nvim"
  install_symlink "${local_opt}/nvim/bin/nvim" "${local_bin}/nvim"
  rm -rf "${stage}"
}

# Official Linux tarball → ~/.local (Alma dnf neovim is often too old for Lazy/Mason).
install_nvim_linux() {
  if local_bin_ready nvim; then
    log "nvim: ${local_bin}/nvim already present"
    return 0
  fi
  local arch
  arch="$(cpu_arch)"
  local asset="nvim-linux-${arch}.tar.gz"
  local url="https://github.com/neovim/neovim/releases/download/stable/${asset}"
  local archive="${download_cache}/${asset}"
  local stage="${download_cache}/nvim-extract"

  download_file "${url}" "${archive}"
  rm -rf "${stage}"
  mkdir -p "${stage}"
  tar -xzf "${archive}" -C "${stage}"

  local extracted
  extracted="$(find "${stage}" -maxdepth 1 -type d -name 'nvim-linux-*' | head -n1 || true)"
  [[ -n "${extracted}" ]] || die "unexpected neovim archive layout (${asset})"
  [[ -x "${extracted}/bin/nvim" ]] || die "nvim binary missing from archive"

  rm -rf "${local_opt}/nvim"
  mkdir -p "${local_opt}" "${local_bin}"
  mv "${extracted}" "${local_opt}/nvim"
  install_symlink "${local_opt}/nvim/bin/nvim" "${local_bin}/nvim"
  rm -rf "${stage}"
  log "nvim: $(${local_bin}/nvim --version | head -n1)"
}

install_tmux_macos() {
  if local_bin_ready tmux; then
    log "tmux: ${local_bin}/tmux already present"
    return 0
  fi
  local tag ver arch
  tag="$(github_latest_tag tmux/tmux-builds v3.8)"
  ver="$(strip_v "${tag}")"
  arch="$(cpu_arch)"
  local url="https://github.com/tmux/tmux-builds/releases/download/${tag}/tmux-${ver}-macos-${arch}.tar.gz"
  install_github_tarball_bin tmux "${url}"
}

install_ripgrep_macos() {
  if local_bin_ready rg; then
    log "rg: ${local_bin}/rg already present"
    return 0
  fi
  local tag ver arch
  tag="$(github_latest_tag BurntSushi/ripgrep 16.0.0)"
  ver="$(strip_v "${tag}")"
  arch="$(rust_arch)"
  local url="https://github.com/BurntSushi/ripgrep/releases/download/${tag}/ripgrep-${ver}-${arch}-apple-darwin.tar.gz"
  install_github_tarball_bin rg "${url}"
}

install_fd_macos() {
  if local_bin_ready fd; then
    log "fd: ${local_bin}/fd already present"
    return 0
  fi
  local tag ver arch
  tag="$(github_latest_tag sharkdp/fd v10.5.2)"
  # fd tags are vX.Y.Z; asset keeps the v prefix on the dirname
  ver="$(strip_v "${tag}")"
  arch="$(rust_arch)"
  local url="https://github.com/sharkdp/fd/releases/download/${tag}/fd-v${ver}-${arch}-apple-darwin.tar.gz"
  install_github_tarball_bin fd "${url}"
}

# Node.js LTS into ~/.local — required by Mason for pyright + bash-language-server (npm).
install_node_macos() {
  if local_bin_ready node && have_cmd npm; then
    log "node: ${local_bin}/node already present ($(node --version 2>/dev/null || true))"
    return 0
  fi
  # Skip download if a usable system/Homebrew node already provides npm
  if have_cmd node && have_cmd npm; then
    log "node: using existing $(command -v node) ($(node --version 2>/dev/null || true))"
    return 0
  fi

  local ver arch node_arch
  ver="$(
    python3 - <<'PY' 2>/dev/null || true
import json, urllib.request
req = urllib.request.Request(
    "https://nodejs.org/dist/index.json",
    headers={"User-Agent": "dotfiles-setup"},
)
with urllib.request.urlopen(req, timeout=30) as resp:
    for rel in json.load(resp):
        if rel.get("lts"):
            print(rel["version"])  # e.g. v22.11.0
            break
PY
  )"
  [[ -n "${ver}" ]] || ver="v22.11.0"
  arch="$(cpu_arch)"
  case "${arch}" in
    arm64)  node_arch="darwin-arm64" ;;
    x86_64) node_arch="darwin-x64" ;;
  esac

  local asset="node-${ver}-${node_arch}.tar.gz"
  local url="https://nodejs.org/dist/${ver}/${asset}"
  local archive="${download_cache}/${asset}"
  local stage="${download_cache}/node-extract"

  download_file "${url}" "${archive}"
  rm -rf "${stage}"
  mkdir -p "${stage}"
  tar -xzf "${archive}" -C "${stage}"

  local extracted
  extracted="$(find "${stage}" -maxdepth 1 -type d -name 'node-v*' | head -n1 || true)"
  [[ -n "${extracted}" && -x "${extracted}/bin/node" ]] || die "unexpected node archive layout"

  rm -rf "${local_opt}/node"
  mkdir -p "${local_opt}"
  mv "${extracted}" "${local_opt}/node"
  local bin
  for bin in node npm npx corepack; do
    if [[ -e "${local_opt}/node/bin/${bin}" ]]; then
      install_symlink "${local_opt}/node/bin/${bin}" "${local_bin}/${bin}"
    fi
  done
  rm -rf "${stage}"
  have_cmd npm || die "npm missing after Node install"
  log "node $(node --version) / npm $(npm --version)"
}

require_macos_system_tools() {
  local missing=0
  local cmd
  for cmd in git curl python3 zsh; do
    if have_cmd "${cmd}"; then
      log "system: ${cmd} → $(command -v "${cmd}")"
    else
      warn "missing ${cmd} — install Xcode Command Line Tools: xcode-select --install"
      missing=1
    fi
  done
  [[ "${missing}" -eq 0 ]] || die "macOS base tools missing (git/curl/python3/zsh)"
}

# JetBrainsMono Nerd Font — required for Telescope / nvim-web-devicons glyphs.
install_nerd_font() {
  local os="$1"
  local font_name="JetBrainsMono"
  local tag ver
  tag="$(github_latest_tag ryanoasis/nerd-fonts v3.3.0)"
  ver="$(strip_v "${tag}")"

  local dest
  case "${os}" in
    macos) dest="${HOME}/Library/Fonts" ;;
    *)     dest="${HOME}/.local/share/fonts" ;;
  esac

  if ls "${dest}"/JetBrainsMonoNerdFont*.ttf >/dev/null 2>&1 \
    || ls "${dest}"/JetBrainsMono*Nerd*.ttf >/dev/null 2>&1; then
    log "nerd-font: JetBrainsMono already in ${dest}"
    return 0
  fi

  local asset="${font_name}.zip"
  local url="https://github.com/ryanoasis/nerd-fonts/releases/download/${tag}/${asset}"
  local archive="${download_cache}/${asset}"
  local stage="${download_cache}/nerd-font-extract"

  mkdir -p "${dest}" "${download_cache}"
  download_file "${url}" "${archive}"
  rm -rf "${stage}"
  mkdir -p "${stage}"
  if have_cmd unzip; then
    unzip -qo "${archive}" -d "${stage}"
  else
    # bsdtar / tar can extract zip on macOS
    tar -xf "${archive}" -C "${stage}" 2>/dev/null || die "unzip/tar required to install Nerd Font"
  fi

  # Copy only the main TTF/OTF faces (skip Windows-compat clutter if present)
  local f count=0
  while IFS= read -r f; do
    cp -f "${f}" "${dest}/"
    count=$((count + 1))
  done < <(find "${stage}" -type f \( -name '*.ttf' -o -name '*.otf' \) ! -path '*/Windows Compatible/*' 2>/dev/null)

  [[ "${count}" -gt 0 ]] || die "no font files found in ${asset}"
  rm -rf "${stage}"

  if have_cmd fc-cache; then
    fc-cache -f "${dest}" >/dev/null 2>&1 || true
  fi
  log "nerd-font: installed ${count} JetBrainsMono faces → ${dest}"
  log "Set your terminal font to \"JetBrainsMono Nerd Font\" (or \"JetBrainsMonoNF\"), then restart the terminal"
}

# ---------------------------------------------------------------------------
# Phase: packages
# ---------------------------------------------------------------------------
phase_packages() {
  local os="$1"
  log "Phase: packages (${os})"

  case "${os}" in
    macos)
      ensure_local_dirs
      require_macos_system_tools
      install_nvim_macos
      install_tmux_macos
      install_ripgrep_macos
      install_fd_macos
      install_node_macos
      install_nerd_font macos
      log "User-local tools in ${local_bin} (override with FORCE_PACKAGES=1 to re-download)"
      ;;
    alma|linux)
      # make+gcc: telescope-fzf-native; unzip+fontconfig: Nerd Font
      # neovim comes from GitHub → ~/.local (dnf nvim is often too old / segfaults Lazy sync)
      ensure_local_dirs
      local -a pkgs=(tmux zsh git ripgrep curl python3 python3-pip nodejs npm unzip fontconfig make gcc)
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
      have_cmd npm || warn "npm not found — Mason cannot install pyright/bashls until Node.js is available"
      install_nvim_linux
      install_nerd_font linux
      ;;
    *)
      die "Unknown OS — install base packages yourself"
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Phase: AI CLIs (grok, Cursor agent, aider)
# ---------------------------------------------------------------------------
# macOS `pip install --user` puts scripts in ~/Library/Python/*/bin, not
# always ~/.local/bin. Prepend both for this process.
prepend_user_python_bins() {
  local d
  shopt -s nullglob
  for d in "${HOME}/Library/Python/"*/bin; do
    PATH="${d}:${PATH}"
  done
  shopt -u nullglob
  PATH="${local_bin}:${PATH}"
  export PATH
}

# True if Cursor Agent CLI is present (not grok's identically named `agent`).
have_cursor_agent() {
  if [[ -x "${local_bin}/cursor-agent" ]] || have_cmd cursor-agent; then
    return 0
  fi
  local agent_path=""
  agent_path="$(command -v agent 2>/dev/null || true)"
  [[ -n "${agent_path}" ]] || return 1
  # Grok ships ~/.grok/bin/agent and often overwrites ~/.local/bin/agent
  case "${agent_path}" in
    */.grok/*) return 1 ;;
  esac
  if [[ -L "${agent_path}" ]]; then
    local target
    target="$(readlink "${agent_path}" 2>/dev/null || true)"
    case "${target}" in
      */.grok/*|*grok*) return 1 ;;
    esac
  fi
  return 0
}

# Grok's installer symlinks ~/.local/bin/agent → grok. Prefer Cursor there;
# grok remains available as `grok`.
restore_cursor_agent_link() {
  local cursor_bin=""
  if [[ -x "${local_bin}/cursor-agent" ]]; then
    cursor_bin="${local_bin}/cursor-agent"
  elif have_cmd cursor-agent; then
    cursor_bin="$(command -v cursor-agent)"
  else
    return 0
  fi
  local agent_link="${local_bin}/agent"
  if [[ -L "${agent_link}" ]]; then
    local target
    target="$(readlink "${agent_link}" 2>/dev/null || true)"
    case "${target}" in
      */.grok/*|*grok*)
        ln -sfn "${cursor_bin}" "${agent_link}"
        log "Restored ${agent_link} → Cursor (grok left as ~/.local/bin/grok)"
        ;;
    esac
  elif [[ ! -e "${agent_link}" ]]; then
    ln -sfn "${cursor_bin}" "${agent_link}"
    log "Linked ${agent_link} → Cursor"
  fi
}

phase_ai() {
  log "Phase: AI tools (grok, Cursor agent, aider)"
  have_cmd curl || die "curl is required"
  have_cmd git || die "git is required"
  ensure_local_dirs
  prepend_user_python_bins

  # --- Cursor Agent CLI first (`agent` / `cursor-agent`) --------------------
  # Install before grok: both claim the name `agent`.
  if have_cursor_agent; then
    log "Cursor agent: already installed"
  else
    log "Cursor agent: installing via https://cursor.com/install"
    curl -fsS https://cursor.com/install | bash
    prepend_user_python_bins
    have_cursor_agent || die "Cursor agent install finished but cursor-agent not on PATH"
  fi

  # --- grok (xAI CLI) -------------------------------------------------------
  if have_cmd grok || [[ -x "${HOME}/.grok/bin/grok" ]]; then
    log "grok: already installed"
  else
    log "grok: installing via https://x.ai/cli/install.sh"
    curl -fsSL https://x.ai/cli/install.sh | bash
    prepend_user_python_bins
  fi
  restore_cursor_agent_link

  # --- aider ----------------------------------------------------------------
  if have_cmd aider || [[ -x "${local_bin}/aider" ]]; then
    log "aider: already installed"
  else
    have_cmd python3 || die "python3 is required for aider — run ./setup.sh --packages"
    log "aider: installing via aider-install"
    python3 -m pip install --user -U aider-install
    prepend_user_python_bins
    # After --revert the wheel can remain in site-packages while the console
    # script under ~/Library/Python/*/bin is gone; force-reinstall restores it.
    if ! have_cmd aider-install; then
      log "aider-install script missing — force-reinstalling pip package"
      python3 -m pip install --user -U --force-reinstall --no-cache-dir aider-install
      prepend_user_python_bins
    fi
    have_cmd aider-install || die "aider-install not on PATH after pip install"
    aider-install
    prepend_user_python_bins
    have_cmd aider || [[ -x "${local_bin}/aider" ]] || \
      die "aider-install ran but aider not on PATH — open a new shell or check ~/.local/bin"
  fi

  log "AI tools phase finished"
  log "  grok          → ~/.grok/bin + ~/.local/bin/grok"
  log "  agent         → Cursor Agent CLI (cursor-agent); grok is invoked as grok"
  log "  cursor-agent  → ~/.local/bin/cursor-agent"
  log "  aider         → ~/.local/bin/aider"
}

# ---------------------------------------------------------------------------
# Phase: API keys
# ---------------------------------------------------------------------------
# Format checks (no network). Prints reason on stderr; returns 0 if OK.
validate_key_format() {
  local var="$1" key="$2"
  local len=${#key}

  # Strip accidental whitespace/newlines from paste
  key="${key//$'\r'/}"
  key="${key//$'\n'/}"
  key="${key#"${key%%[![:space:]]*}"}"
  key="${key%"${key##*[![:space:]]}"}"

  if [[ -z "${key}" ]]; then
    printf 'empty key\n' >&2
    return 1
  fi
  if [[ "${key}" == *$'\t'* || "${key}" == *' '* ]]; then
    printf 'key contains whitespace — paste once, no spaces\n' >&2
    return 1
  fi

  case "${var}" in
    XAI_API_KEY)
      local count
      count="$(printf '%s' "${key}" | grep -o 'xai-' | wc -l | tr -d ' ')"
      if [[ "${count}" -gt 1 ]]; then
        printf 'looks pasted %s times (multiple "xai-" prefixes)\n' "${count}" >&2
        return 1
      fi
      if [[ "${key}" != xai-* ]]; then
        printf 'expected key to start with "xai-"\n' >&2
        return 1
      fi
      if (( len < 20 || len > 200 )); then
        printf 'unexpected length %s (want roughly 20–200 chars)\n' "${len}" >&2
        return 1
      fi
      ;;
    CURSOR_API_KEY)
      if (( len < 20 || len > 300 )); then
        printf 'unexpected length %s (want roughly 20–300 chars)\n' "${len}" >&2
        return 1
      fi
      ;;
  esac
  return 0
}

# Live check against provider APIs. Returns 0 if accepted.
validate_key_live() {
  local var="$1" key="$2"
  have_cmd curl || {
    warn "curl missing — skipping live ${var} check"
    return 0
  }

  local code body
  body="$(mktemp)"
  case "${var}" in
    XAI_API_KEY)
      code="$(
        curl -sS -o "${body}" -w '%{http_code}' --max-time 15 \
          -H "Authorization: Bearer ${key}" \
          -H "Content-Type: application/json" \
          https://api.x.ai/v1/api-key 2>/dev/null || echo "000"
      )"
      if [[ "${code}" == "200" ]]; then
        if grep -q '"api_key_blocked"[[:space:]]*:[[:space:]]*true' "${body}" 2>/dev/null \
          || grep -q '"api_key_disabled"[[:space:]]*:[[:space:]]*true' "${body}" 2>/dev/null; then
          rm -f "${body}"
          printf 'key is blocked or disabled on xAI\n' >&2
          return 1
        fi
        rm -f "${body}"
        return 0
      fi
      printf 'xAI rejected key (HTTP %s)\n' "${code}" >&2
      rm -f "${body}"
      return 1
      ;;
    CURSOR_API_KEY)
      local url last_code="000"
      for url in \
        "https://api.cursor.com/v1/me" \
        "https://api.cursor.com/auth/me" \
        "https://api2.cursor.sh/auth/full_stripe_profile"
      do
        code="$(
          curl -sS -o "${body}" -w '%{http_code}' --max-time 15 \
            -H "Authorization: Bearer ${key}" \
            -H "Content-Type: application/json" \
            "${url}" 2>/dev/null || echo "000"
        )"
        last_code="${code}"
        if [[ "${code}" == "200" ]]; then
          rm -f "${body}"
          return 0
        fi
        # Basic auth variant (key as username)
        code="$(
          curl -sS -o "${body}" -w '%{http_code}' --max-time 15 \
            -u "${key}:" \
            "${url}" 2>/dev/null || echo "000"
        )"
        last_code="${code}"
        if [[ "${code}" == "200" ]]; then
          rm -f "${body}"
          return 0
        fi
      done
      # Do not use `agent status` as a fallback: it can report a prior browser
      # login even when CURSOR_API_KEY is wrong.
      printf 'Cursor rejected key (HTTP %s)\n' "${last_code}" >&2
      rm -f "${body}"
      return 1
      ;;
    *)
      rm -f "${body}"
      return 0
      ;;
  esac
}

# Ask: try again / skip [/ keep existing]. Sets REPLY to retry|skip|keep
ask_key_failure_action() {
  local var="$1" has_existing="$2"
  local choice=""
  if [[ ! -t 0 ]]; then
    REPLY=skip
    return 0
  fi
  if [[ "${has_existing}" == "1" ]]; then
    printf '    Key invalid. [t]ry again / [s]kip / [k]eep existing masked value? [t]: '
  else
    printf '    Key invalid. [t]ry again / [s]kip for now? [t]: '
  fi
  IFS= read -r choice || true
  choice="$(printf '%s' "${choice}" | tr '[:upper:]' '[:lower:]')"
  case "${choice}" in
    ''|t|try|r|retry) REPLY=retry ;;
    s|skip) REPLY=skip ;;
    k|keep)
      if [[ "${has_existing}" == "1" ]]; then
        REPLY=keep
      else
        REPLY=retry
      fi
      ;;
    *) REPLY=retry ;;
  esac
}

prompt_key() {
  # $1=VAR_NAME  $2=human label  $3=docs URL
  # Loops until a key validates, user skips, or keeps a still-valid existing value.
  local var="$1" label="$2" docs="$3"
  local current="${!var:-}"
  local input="" reason="" has_existing=0

  [[ -n "${current}" ]] && has_existing=1

  printf '\n'
  log "${label}"
  printf '    Docs: %s\n' "${docs}"
  if [[ -n "${current}" ]]; then
    printf '    Current: %s\n' "$(mask_key "${current}")"
  fi

  if [[ ! -t 0 ]]; then
    if [[ -n "${current}" ]]; then
      if reason="$(validate_key_format "${var}" "${current}" 2>&1)" \
        && validate_key_live "${var}" "${current}" 2>/dev/null; then
        log "No TTY — keeping existing ${var}"
      else
        warn "No TTY — existing ${var} failed checks (${reason:-live API}); clear it or re-run ./setup.sh --keys"
        printf -v "${var}" '%s' ""
        export "${var}"
      fi
    else
      warn "No TTY — ${var} unset; edit ${secrets_file} or re-run ./setup.sh --keys in a terminal"
    fi
    return 0
  fi

  while true; do
    if [[ -n "${current}" ]]; then
      printf '    Enter new key (or press Enter to keep): '
    else
      printf '    Enter key (or press Enter to skip): '
    fi
    stty -echo
    IFS= read -r input || true
    stty echo
    printf '\n'

    # Trim CR/whitespace from paste
    input="${input//$'\r'/}"
    input="${input#"${input%%[![:space:]]*}"}"
    input="${input%"${input##*[![:space:]]}"}"

    if [[ -z "${input}" ]]; then
      if [[ -z "${current}" ]]; then
        log "Skipping ${var}"
        printf -v "${var}" '%s' ""
        export "${var}"
        return 0
      fi
      # Re-validate existing before keeping it
      if reason="$(validate_key_format "${var}" "${current}" 2>&1)"; then
        log "Checking existing ${var} with provider…"
        if reason="$(validate_key_live "${var}" "${current}" 2>&1)"; then
          log "Keeping existing ${var}"
          printf -v "${var}" '%s' "${current}"
          export "${var}"
          return 0
        fi
      fi
      warn "Existing ${var} is not valid: ${reason}"
      ask_key_failure_action "${var}" 1
      case "${REPLY}" in
        keep)
          warn "Keeping invalid existing ${var} (not recommended)"
          printf -v "${var}" '%s' "${current}"
          export "${var}"
          return 0
          ;;
        skip)
          log "Clearing ${var}"
          printf -v "${var}" '%s' ""
          export "${var}"
          current=""
          has_existing=0
          return 0
          ;;
        retry) current=""; has_existing=0; continue ;;
      esac
    fi

    if ! reason="$(validate_key_format "${var}" "${input}" 2>&1)"; then
      warn "Format check failed: ${reason}"
      ask_key_failure_action "${var}" "${has_existing}"
      case "${REPLY}" in
        keep)
          printf -v "${var}" '%s' "${current}"
          export "${var}"
          log "Keeping existing ${var}"
          return 0
          ;;
        skip)
          log "Skipping ${var}"
          printf -v "${var}" '%s' ""
          export "${var}"
          return 0
          ;;
        retry) continue ;;
      esac
    fi

    log "Checking ${var} with provider…"
    if ! reason="$(validate_key_live "${var}" "${input}" 2>&1)"; then
      warn "Live check failed: ${reason}"
      ask_key_failure_action "${var}" "${has_existing}"
      case "${REPLY}" in
        keep)
          printf -v "${var}" '%s' "${current}"
          export "${var}"
          log "Keeping existing ${var}"
          return 0
          ;;
        skip)
          log "Skipping ${var}"
          printf -v "${var}" '%s' ""
          export "${var}"
          return 0
          ;;
        retry) continue ;;
      esac
    fi

    printf -v "${var}" '%s' "${input}"
    export "${var}"
    log "Accepted ${var}"
    return 0
  done
}

write_secrets_file() {
  mkdir -p "${secrets_dir}"
  local tmp
  tmp="$(mktemp "${secrets_dir}/.secrets.XXXXXX")"
  chmod 600 "${tmp}"
  cat >"${tmp}" <<EOF
# Generated by setup.sh — do not commit. chmod 600.
# Refresh anytime:  ./setup.sh --keys
# Sourced by ~/.zpath / ~/.zshrc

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
    if [[ -f "${secrets_file}" ]]; then
      rm -f "${secrets_file}"
      log "Removed ${secrets_file} (no keys set)"
    else
      warn "No keys set — secrets file not written"
    fi
    return 0
  fi

  write_secrets_file

  # Keys are in the file; this process has them exported, but the user's shell
  # may still be bash without a sourced profile. Spell out how to pick them up.
  log "Keys load from ${secrets_file} via ~/.zpath (zsh) or ~/.profile / ~/.bashrc (bash)"
  log "In this shell now:  source ${secrets_file}"
  log "Or open a new login shell / run:  exec zsh"
  if have_cmd grok; then
    log "Check: grok models   # should say \"You are using XAI_API_KEY\""
  fi
  if have_cmd cursor-agent || have_cmd agent; then
    log "Check: agent models  # lists models when CURSOR_API_KEY is set"
    log "Note: agent status may still say \"Not logged in\" — that means browser login; API key auth is separate"
  fi
}

# ---------------------------------------------------------------------------
# Phase: links
# ---------------------------------------------------------------------------
phase_links() {
  log "Phase: links"

  mkdir -p "${olddir}"

  # Drop legacy vim Pathogen links; bashrc is linked again (Alma bash needs secrets).
  local legacy
  for legacy in vimrc vim; do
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

  # User-facing scripts under scripts/ (avoid repo path "bin/" — often gitignored globally)
  mkdir -p "${local_bin}"
  local script
  for script in dothelp migrate-bash-history; do
    if [[ -f "${dir}/scripts/${script}" ]]; then
      chmod +x "${dir}/scripts/${script}"
      install_symlink "${dir}/scripts/${script}" "${local_bin}/${script}"
    else
      warn "scripts/${script} missing — pull latest repo, then re-run ./setup.sh --links"
    fi
  done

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

  # Prefer user-local nvim from --packages (especially Alma).
  export PATH="${local_bin}:${PATH}"

  have_cmd git || die "git is required (lazy.nvim clones plugins)"
  have_cmd nvim || die "nvim not on PATH — run ./setup.sh --packages first"

  if ! already_linked "${HOME}/.config/nvim" "${dir}/nvim"; then
    warn "~/.config/nvim is not linked to this repo; linking now"
    link_one "${dir}/nvim" "${HOME}/.config/nvim" "nvim"
  fi

  local nvim_bin nvim_ver
  nvim_bin="$(command -v nvim)"
  nvim_ver="$("${nvim_bin}" --version 2>/dev/null | head -n1 || true)"
  log "Using ${nvim_bin}${nvim_ver:+ (${nvim_ver})}"

  # Headless Lazy sync can return non-zero / segfault on flaky builds; don't abort bootstrap.
  set +e
  "${nvim_bin}" --headless "+Lazy! sync" "+qa"
  local rc=$?
  set -e
  if [[ "${rc}" -ne 0 ]]; then
    warn "Lazy sync exited ${rc}. Open nvim and run :Lazy sync (then :checkhealth)."
    return 0
  fi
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
# Backup / revert
# ---------------------------------------------------------------------------
snapshot_one() {
  # Copy $HOME/$1 into $2/home/$1. Symlinks are recorded as target files only
  # (avoids copying through ~/.config/nvim → this repo).
  local rel="$1" dest_root="$2"
  local src="${HOME}/${rel}"
  local dest="${dest_root}/home/${rel}"
  [[ -e "${src}" || -L "${src}" ]] || return 0
  mkdir -p "$(dirname "${dest}")"
  if [[ -L "${src}" ]]; then
    readlink "${src}" >"${dest}.symlink-target"
    log "Snapshot ${rel} (symlink → $(cat "${dest}.symlink-target"))"
    return 0
  fi
  if [[ -d "${src}" ]]; then
    mkdir -p "${dest}"
    if have_cmd rsync; then
      rsync -a --delete "${src}/" "${dest}/"
    else
      cp -a "${src}/." "${dest}/"
    fi
  else
    cp -a "${src}" "${dest}"
  fi
  log "Snapshot ${rel}"
}

phase_backup() {
  log "Phase: backup home configs"
  mkdir -p "${backup_root}"
  local stamp dest
  stamp="$(date +%Y%m%d-%H%M%S)"
  dest="${backup_root}/${stamp}"
  mkdir -p "${dest}/home"

  local rel
  for rel in "${managed_home_paths[@]}"; do
    snapshot_one "${rel}" "${dest}"
  done

  # Also keep whatever is already in ~/dotfiles_old (prior per-file backups).
  if [[ -d "${olddir}" ]]; then
    mkdir -p "${dest}/dotfiles_old"
    rsync -a "${olddir}/" "${dest}/dotfiles_old/" 2>/dev/null || cp -a "${olddir}/." "${dest}/dotfiles_old/"
    log "Snapshot ~/dotfiles_old"
  fi

  {
    echo "timestamp=${stamp}"
    echo "repo=${dir}"
    echo "host=$(hostname 2>/dev/null || true)"
    echo "user=${USER:-}"
    echo "os=$(detect_os)"
    if have_cmd git; then
      echo "git_excludesFile=$(git config --global --get core.excludesFile || true)"
    fi
  } >"${dest}/meta.txt"

  ln -sfn "${dest}" "${backup_latest}"
  log "Backup written → ${dest}"
  log "Latest pointer → ${backup_latest}"
  BACKUP_TAKEN=1
}

remove_managed_symlink() {
  local link="$1"
  [[ -L "${link}" ]] || return 0
  local target
  target="$(readlink "${link}" || true)"
  case "${target}" in
    "${dir}"/*|*/dotfiles/*|*/dotfiles-master/*)
      rm -f "${link}"
      log "Removed symlink ${link} → ${target}"
      ;;
  esac
}

remove_path() {
  local p="$1"
  if [[ -e "${p}" || -L "${p}" ]]; then
    rm -rf "${p}"
    log "Removed ${p}"
  fi
}

# Remove a ~/.local/bin entry only if it looks like one we installed.
remove_managed_bin() {
  local name="$1"
  local p="${local_bin}/${name}"
  [[ -e "${p}" || -L "${p}" ]] || return 0
  if [[ -L "${p}" ]]; then
    local target
    target="$(readlink "${p}" || true)"
    case "${target}" in
      "${local_opt}/nvim/"*|"${local_opt}/node/"*|"${local_bin}/cursor-agent"|*/.grok/*|*/cursor-agent/*|*/aider-chat/*|*/uv/tools/aider*|*/scripts/dothelp|*/scripts/migrate-bash-history)
        remove_path "${p}"
        return 0
        ;;
    esac
  fi
  case "${name}" in
    nvim|tmux|rg|fd|node|npm|npx|corepack|grok|agent|cursor-agent|aider|dothelp|migrate-bash-history)
      # Regular files from our tarball installs (tmux/rg/fd) or leftover links
      remove_path "${p}"
      ;;
  esac
}

is_our_dotfiles_target() {
  local target="$1"
  case "${target}" in
    "${dir}"/*|*/dotfiles/*|*/dotfiles-master/*) return 0 ;;
  esac
  return 1
}

# Map managed relative path → name under ~/dotfiles_old
dotfiles_old_name() {
  case "$1" in
    .zshrc) echo zshrc ;;
    .zprofile) echo zprofile ;;
    .zpath) echo zpath ;;
    .tmux.conf) echo tmux.conf ;;
    .gitignore) echo gitignore ;;
    .bashrc) echo bashrc ;;
    .profile) echo profile ;;
    .vimrc) echo vimrc ;;
    .config/nvim) echo nvim ;;
    *) basename "$1" ;;
  esac
}

restore_one_from_backup() {
  local rel="$1" backup_dir="$2"
  local dest="${HOME}/${rel}"
  local snap="${backup_dir}/home/${rel}"
  local link_target_file="${snap}.symlink-target"
  local old_name old_snap

  old_name="$(dotfiles_old_name "${rel}")"
  old_snap="${backup_dir}/dotfiles_old/${old_name}"

  # Always drop our current symlink first.
  if [[ -L "${dest}" ]]; then
    remove_managed_symlink "${dest}"
  fi

  # Snapshot recorded a symlink.
  if [[ -f "${link_target_file}" ]]; then
    local target
    target="$(cat "${link_target_file}")"
    if is_our_dotfiles_target "${target}"; then
      # Backup was taken while already linked to this repo — that is not a
      # pre-bootstrap original. Prefer ~/dotfiles_old from the snapshot.
      if [[ -e "${old_snap}" || -L "${old_snap}" ]]; then
        mkdir -p "$(dirname "${dest}")"
        [[ -e "${dest}" || -L "${dest}" ]] && rm -rf "${dest}"
        cp -a "${old_snap}" "${dest}"
        log "Restored ${dest} from snapshot dotfiles_old/${old_name}"
        return 0
      fi
      log "Left ${dest} absent (snapshot only had our symlink)"
      return 0
    fi
    mkdir -p "$(dirname "${dest}")"
    [[ -e "${dest}" || -L "${dest}" ]] && rm -rf "${dest}"
    ln -s "${target}" "${dest}"
    log "Restored symlink ${dest} → ${target}"
    return 0
  fi

  # Snapshot recorded a real file/directory (true pre-bootstrap state).
  if [[ -e "${snap}" || -L "${snap}" ]]; then
    mkdir -p "$(dirname "${dest}")"
    [[ -e "${dest}" || -L "${dest}" ]] && rm -rf "${dest}"
    cp -a "${snap}" "${dest}"
    log "Restored ${dest}"
    return 0
  fi

  # Nothing in snapshot home/ — try dotfiles_old, else leave absent.
  if [[ -e "${old_snap}" || -L "${old_snap}" ]]; then
    mkdir -p "$(dirname "${dest}")"
    [[ -e "${dest}" || -L "${dest}" ]] && rm -rf "${dest}"
    cp -a "${old_snap}" "${dest}"
    log "Restored ${dest} from snapshot dotfiles_old/${old_name}"
  fi
}

phase_revert() {
  local backup_dir="${1:-}"
  log "Phase: revert"

  if [[ -z "${backup_dir}" ]]; then
    if [[ -L "${backup_latest}" || -d "${backup_latest}" ]]; then
      backup_dir="$(readlink "${backup_latest}" 2>/dev/null || true)"
      [[ -n "${backup_dir}" && -d "${backup_dir}" ]] || backup_dir="${backup_latest}"
    fi
  fi

  if [[ -n "${backup_dir}" && -d "${backup_dir}" ]]; then
    log "Using backup: ${backup_dir}"
  else
    warn "No snapshot under ${backup_root} — will still remove managed installs/symlinks"
    warn "Prior per-file copies (if any) are in ${olddir}"
    backup_dir=""
  fi

  # --- remove tools we install (user-local; never dnf erase) ---------------
  local b
  for b in nvim tmux rg fd node npm npx corepack grok agent cursor-agent aider dothelp migrate-bash-history; do
    remove_managed_bin "${b}"
  done
  remove_path "${local_opt}/nvim"
  remove_path "${local_opt}/node"
  remove_path "${HOME}/.grok"
  remove_path "${local_prefix}/share/cursor-agent"
  remove_path "${local_prefix}/share/nvim"
  remove_path "${local_prefix}/share/uv/tools/aider-chat"
  remove_path "${HOME}/.cache/dotfiles"
  remove_path "${secrets_file}"

  # Alma helper link
  if [[ -L "${HOME}/bin/fd" ]]; then
    local fd_target
    fd_target="$(readlink "${HOME}/bin/fd" || true)"
    if [[ "${fd_target}" == *fdfind* ]]; then
      remove_path "${HOME}/bin/fd"
    fi
  fi

  # macOS pip user scripts we pulled in for aider-install / uv
  local pybin
  shopt -s nullglob
  for pybin in "${HOME}/Library/Python/"*/bin; do
    [[ -d "${pybin}" ]] || continue
    remove_path "${pybin}/aider-install"
    # leave uv/uvx if user may share them — only remove if next to aider-install install
  done
  shopt -u nullglob

  # --- restore or drop managed home configs --------------------------------
  local rel
  if [[ -n "${backup_dir}" ]]; then
    for rel in "${managed_home_paths[@]}"; do
      restore_one_from_backup "${rel}" "${backup_dir}"
    done
  else
    for rel in "${managed_home_paths[@]}"; do
      remove_managed_symlink "${HOME}/${rel}"
    done
    # Fall back to ~/dotfiles_old for common names
    if [[ -d "${olddir}" ]]; then
      local name
      for name in zshrc zprofile zpath tmux.conf gitignore bashrc profile vimrc nvim; do
        if [[ -e "${olddir}/${name}" || -L "${olddir}/${name}" ]]; then
          local dest
          if [[ "${name}" == "nvim" ]]; then
            dest="${HOME}/.config/nvim"
          else
            dest="${HOME}/.${name}"
          fi
          if [[ ! -e "${dest}" && ! -L "${dest}" ]]; then
            mkdir -p "$(dirname "${dest}")"
            cp -a "${olddir}/${name}" "${dest}"
            log "Restored ${dest} from ${olddir}/${name}"
          fi
        fi
      done
    fi
  fi

  # git excludesFile: only unset if it points at our ~/.gitignore and backup says it was empty
  if have_cmd git; then
    local current
    current="$(git config --global --get core.excludesFile || true)"
    if [[ "${current}" == "${HOME}/.gitignore" ]]; then
      local prev=""
      if [[ -n "${backup_dir}" && -f "${backup_dir}/meta.txt" ]]; then
        prev="$(sed -n 's/^git_excludesFile=//p' "${backup_dir}/meta.txt" | head -1)"
      fi
      if [[ -z "${prev}" ]]; then
        git config --global --unset-all core.excludesFile 2>/dev/null || true
        log "Unset git core.excludesFile"
      fi
    fi
  fi

  log "Revert finished. Open a new shell (exec zsh -l) to refresh PATH."
  log "Note: Alma/RHEL dnf packages (tmux/neovim/…) were left installed."
  log "The git clone of this repo was not deleted."
}

maybe_auto_backup() {
  [[ "${SKIP_BACKUP:-0}" == "1" ]] && return 0
  [[ "${BACKUP_TAKEN}" -eq 1 ]] && return 0
  # Only snapshot when we are about to mutate the environment.
  if [[ "${DO_PACKAGES}" -eq 1 || "${DO_AI}" -eq 1 || "${DO_LINKS}" -eq 1 \
     || "${DO_KEYS}" -eq 1 || "${DO_NVIM}" -eq 1 || "${DO_BACKUP}" -eq 1 ]]; then
    phase_backup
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
      --backup)   DO_BACKUP=1 ;;
      --revert)
        DO_REVERT=1
        if [[ $# -ge 2 && "$2" != -* ]]; then
          REVERT_FROM="$2"
          shift
        fi
        ;;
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

# Prefer user-local bins for this process (macOS installs land here).
mkdir -p "${local_bin}"
export PATH="${local_bin}:${PATH}"

# Revert is exclusive — do not mix with install phases.
if [[ "${DO_REVERT}" -eq 1 ]]; then
  phase_revert "${REVERT_FROM}"
  log "Done."
  exit 0
fi

# Snapshot before mutating (and when --backup alone).
maybe_auto_backup
if [[ "${DO_BACKUP}" -eq 1 \
   && "${DO_PACKAGES}" -eq 0 && "${DO_AI}" -eq 0 && "${DO_LINKS}" -eq 0 \
   && "${DO_KEYS}" -eq 0 && "${DO_NVIM}" -eq 0 ]]; then
  log "Done."
  exit 0
fi

# Order: packages → ai → links → keys → nvim
[[ "${DO_PACKAGES}" -eq 1 ]] && phase_packages "${OS}"
[[ "${DO_AI}" -eq 1 ]]       && phase_ai
[[ "${DO_LINKS}" -eq 1 ]]    && phase_links
[[ "${DO_KEYS}" -eq 1 ]]     && phase_keys
[[ "${DO_NVIM}" -eq 1 ]]     && phase_nvim

nudge_shell

log "Done."
if [[ "${DO_LINKS}" -eq 1 ]]; then
  log "Reload shell: exec zsh   |  local overrides: ~/.zshrc.local"
fi
if [[ "${DO_KEYS}" -eq 1 ]]; then
  log "Keys file: ${secrets_file} — refresh with ./setup.sh --keys"
  log "If grok/agent say not authenticated: source ${secrets_file}   (or exec zsh)"
fi
if [[ "${DO_AI}" -eq 1 ]]; then
  log "Try: grok | agent | aider --model xai/grok-4"
fi
if [[ "${BACKUP_TAKEN}" -eq 1 ]]; then
  log "Pre-bootstrap backup: ${backup_latest}  |  undo: ./setup.sh --revert"
fi
if [[ "${DO_NVIM}" -eq 0 && "${DO_LINKS}" -eq 1 && "${DO_AI}" -eq 0 ]]; then
  log "Next: ./setup.sh --ai && ./setup.sh --keys && ./setup.sh --nvim"
fi
