# Dotfiles

Personal environment for **macOS** and **Alma Linux** (RHEL-like): **zsh**, **tmux**, **Neovim**, plus AI CLIs (**grok**, **Cursor agent**, **aider**).

This tree used to be bash + Pathogen/git-submodules + deoplete + NERDTree. It now targets:

| Area | Stack |
|------|--------|
| Shell | zsh (`zshrc`), vi-mode line editing |
| Multiplexer | tmux (`tmux.conf`), vi keys, OS clipboard |
| Editor | Neovim (`nvim/`), **lazy.nvim** (no Pathogen, no submodules) |
| Completion | **nvim-cmp** + LSP (**Mason** / pyright) — not deoplete |
| Navigation | **Telescope** (file browser + find/grep) — not NERDTree/ctrlp |
| AI CLIs | **grok** (xAI), **agent** (Cursor), **aider** |

Classic Vim is not supported; `vimrc` is a stub. Shell aliases map `vi`/`vim` → `nvim`.

---

## Quick start

```bash
git clone <this-repo> ~/dotfiles   # or unpack anywhere
cd ~/dotfiles

./setup.sh --all                   # packages → ai → links → keys → nvim
chsh -s "$(command -v zsh)"        # once per machine
exec zsh
```

Or step by step:

```bash
./setup.sh --packages   # OS packages
./setup.sh --ai         # grok + Cursor agent + aider
./setup.sh              # symlinks (default)
./setup.sh --keys       # prompt for xAI + Cursor API keys
./setup.sh --nvim       # Lazy! sync
```

| Flag | What it does |
|------|----------------|
| *(none)* / `--links` | Idempotent symlinks into `$HOME` |
| `--packages` | Install OS dependencies |
| `--ai` | Install grok, Cursor Agent CLI, aider |
| `--keys` | Prompt for / refresh API keys → `~/.config/dotfiles/secrets.env` |
| `--nvim` | `nvim --headless '+Lazy! sync' +qa` |
| `--all` | packages → ai → links → keys → nvim |
| `--help` | Usage |

| Env var | Effect |
|---------|--------|
| `SKIP_PACKAGES=1` | Skip `--packages` even with `--all` |
| `SKIP_KEYS=1` | Skip key prompts even with `--all` |

Re-running is safe: correct symlinks are left alone; conflicts go to `~/dotfiles_old/`.

---

## What gets installed

### OS packages (`./setup.sh --packages`)

| Tool | macOS (Homebrew) | Alma / RHEL (`dnf`/`yum`) | Why |
|------|------------------|---------------------------|-----|
| tmux | `tmux` | `tmux` | Multiplexer |
| Neovim | `neovim` | `neovim` | Editor |
| zsh | *(usually present)* | `zsh` | Shell |
| git | `git` | `git` | lazy.nvim + AI installers |
| curl | `curl` | `curl` | grok / Cursor install scripts |
| ripgrep | `ripgrep` | `ripgrep` | Telescope live grep |
| fd | `fd` | `fd-find` → `~/bin/fd` | Telescope find |
| Python 3 | `python3` | `python3`, `python3-pip` | aider |

### AI tools (`./setup.sh --ai`)

| Tool | Install method | Binary location | Auth |
|------|----------------|-----------------|------|
| **grok** (xAI Grok Build CLI) | `curl -fsSL https://x.ai/cli/install.sh \| bash` | `~/.grok/bin/grok` | `XAI_API_KEY` or `grok login` |
| **Cursor Agent CLI** | `curl -fsS https://cursor.com/install \| bash` | `~/.local/bin/agent` (+ `cursor-agent`) | `CURSOR_API_KEY` or `agent login` |
| **aider** | `pip install aider-install` → `aider-install` | `~/.local/bin/aider` | `XAI_API_KEY` for `xai/*` models |

Already-present binaries are skipped (idempotent).

### Symlinks (`./setup.sh` / `--links`)

| In repo | On disk |
|---------|---------|
| `zshrc` | `~/.zshrc` |
| `tmux.conf` | `~/.tmux.conf` |
| `gitignore` | `~/.gitignore` (+ `core.excludesFile` if unset) |
| `nvim/` | `~/.config/nvim` |

### Secrets (`./setup.sh --keys`)

| File | Contents |
|------|----------|
| `~/.config/dotfiles/secrets.env` | `export XAI_API_KEY=…` and/or `export CURSOR_API_KEY=…` (mode `600`) |

Sourced automatically by `zshrc`. **Never committed.** Template: `secrets.env.example`.

### Neovim plugins (`./setup.sh --nvim` / first launch)

Managed by **lazy.nvim** under `~/.local/share/nvim/lazy/` (not git submodules):

- telescope.nvim + file-browser + fzf-native  
- nvim-cmp + LuaSnip  
- mason.nvim + nvim-lspconfig (pyright, lua_ls, bashls)  
- vim-airline  
- vim-solidity  

Language servers download via **Mason** on first LSP use (`:Mason`).

---

## API keys

### First-time setup

`--all` includes `--keys`. You will be prompted (input hidden) for:

1. **xAI API key** — [console.x.ai](https://console.x.ai/) — used by `grok` and `aider --model xai/…`
2. **Cursor API key** — [Cursor Dashboard → API Keys](https://cursor.com/dashboard?tab=api-keys) — used by `agent`

Press **Enter** to skip a key. Keys are written to `~/.config/dotfiles/secrets.env`.

### Refresh / renew keys later

```bash
./setup.sh --keys
```

If a key is already set (from the secrets file or the environment), the prompt shows a masked value (`xai-…Ab12`) and **Enter keeps it**; typing a new value replaces it.

Manual edit:

```bash
${EDITOR:-nvim} ~/.config/dotfiles/secrets.env
chmod 600 ~/.config/dotfiles/secrets.env
exec zsh   # reload
```

### Using the tools

```bash
grok                          # xAI coding agent TUI
agent                         # Cursor Agent CLI
aider --model xai/grok-4      # aider with Grok (needs XAI_API_KEY)

# Optional browser login instead of / in addition to API keys:
grok login
agent login
```

---

## Layout

```
├── setup.sh              # phased bootstrap
├── README.md
├── zshrc
├── bashrc                # minimal legacy fallback
├── tmux.conf
├── gitignore
├── secrets.env.example   # template only — real keys stay in $HOME
├── vimrc                 # stub → use Neovim
└── nvim/
    ├── init.lua
    ├── lua/config/
    ├── lua/plugins/
    ├── colors/molokai.vim
    └── ftplugin/
```

---

## Neovim cheatsheet

Leader is `,`.

| Key | Action |
|-----|--------|
| `,m` | Telescope file browser (was NERDTree) |
| `Ctrl-p` / `,ff` | Find files (was ctrlp) |
| `,fg` | Live grep (needs `ripgrep`) |
| `,fb` | Buffers |
| `,td` | Grep TODO/FIXME/XXX (was TaskList) |
| `gd` `K` `,rn` `,ca` | LSP definition / hover / rename / code action |
| `,f` / `,F` | Fold toggle |
| `, ` (leader+space) | Clear search highlight |

```text
:Lazy sync     " update plugins
:Mason         " language servers
```

---

## tmux

- Default shell: zsh (Homebrew / Alma paths detected)
- Vi pane movement: `h j k l`; resize: `Alt-h/j/k/l`
- Splits in current path: `\|` and `-`
- Copy-mode vi; yank uses `pbcopy` (macOS), `wl-copy` or `xclip` (Linux)
- Reload: `prefix` then `r`

---

## Platforms

**macOS:** Homebrew for OS packages; official curl installers for grok/Cursor; pip/`aider-install` for aider. zsh is usually already the login shell. `~/.local/bin` and `~/.grok/bin` are on `PATH` via `zshrc`.

**Alma / RHEL-like:** `dnf`/`yum` for OS packages (including `python3`/`pip`). Same curl installers for grok/Cursor. `fd-find` may ship as `fdfind`; `--packages` links `~/bin/fd` when needed.

Machine-specific shell tweaks: **`~/.zshrc.local`** (sourced if present; not in git).

---

## Optional next steps

- Install **zsh-autosuggestions** / **zsh-syntax-highlighting** via brew or dnf and source them from `~/.zshrc.local`
- Add more Mason servers (`:MasonInstall …`)
- Prefer interactive login (`grok login` / `agent login`) on personal machines; keep API keys for SSH/CI/automation
