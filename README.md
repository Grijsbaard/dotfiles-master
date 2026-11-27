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

**Cheat sheet:** `dothelp` (or `cheat`) — all shortcuts by context; full tables also in [Commands & shortcuts](#commands--shortcuts).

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
./setup.sh --packages   # macOS: ~/.local bins; Alma: dnf
./setup.sh --ai         # grok + Cursor agent + aider
./setup.sh              # symlinks (default)
./setup.sh --keys       # prompt for xAI + Cursor API keys
./setup.sh --nvim       # Lazy! sync
```

| Flag | What it does |
|------|----------------|
| *(none)* / `--links` | Idempotent symlinks into `$HOME` |
| `--packages` | Install dependencies (see below) |
| `--ai` | Install grok, Cursor Agent CLI, aider |
| `--keys` | Prompt for / refresh API keys → `~/.config/dotfiles/secrets.env` |
| `--nvim` | `nvim --headless '+Lazy! sync' +qa` |
| `--all` | packages → ai → links → keys → nvim |
| `--backup` | Snapshot home configs only |
| `--revert` | Undo bootstrap (restore latest snapshot + remove managed installs) |
| `--revert DIR` | Same, using a specific backup directory |
| `--help` | Usage |

| Env var | Effect |
|---------|--------|
| `SKIP_PACKAGES=1` | Skip `--packages` even with `--all` |
| `SKIP_KEYS=1` | Skip key prompts even with `--all` |
| `SKIP_BACKUP=1` | Do not auto-snapshot before mutating phases |
| `FORCE_PACKAGES=1` | Re-download macOS user-local binaries even if present |

Re-running is safe: correct symlinks are left alone; conflicts go to `~/dotfiles_old/`.

### Backup & revert

Before any mutating phase (`--packages`, `--ai`, `--links`, `--keys`, `--nvim`, `--all`), `setup.sh` snapshots the current home configs into:

```text
~/.config/dotfiles/backups/<timestamp>/
~/.config/dotfiles/backups/latest   → most recent
```

Each snapshot records `.zshrc`, `.tmux.conf`, `.gitignore`, `.bashrc`, `.vimrc`, `.config/nvim` (symlink target or directory), plus `~/dotfiles_old` if present, and the previous `git core.excludesFile` value.

```bash
./setup.sh --backup          # snapshot only
./setup.sh --revert          # restore latest snapshot + remove managed tools
./setup.sh --revert ~/.config/dotfiles/backups/20261127-120000
```

**`--revert` removes:** user-local macOS bins (`nvim`/`tmux`/`rg`/`fd`/`node`/`npm`), grok, Cursor agent, aider, Neovim plugin data under `~/.local/share/nvim`, download cache, and `secrets.env`. It restores prior configs from the snapshot (or falls back to `~/dotfiles_old`).

**`--revert` does not:** delete the git clone of this repo, uninstall Alma/RHEL `dnf`/`yum` packages, or touch `~/.zshrc.local`.

---

## What gets installed

### Dependencies (`./setup.sh --packages`)

**macOS** uses **per-user binaries** under `~/.local` (no Homebrew). That avoids multi-user permission fights on a shared Mac. **Alma** still uses `dnf`/`yum`.

| Tool | macOS | Alma / RHEL | Why |
|------|-------|-------------|-----|
| Neovim | GitHub `stable` → `~/.local/opt/nvim` + `~/.local/bin/nvim` | same GitHub tarball → `~/.local` (not dnf; Alma’s package is often too old) | Editor |
| tmux | [tmux-builds](https://github.com/tmux/tmux-builds) → `~/.local/bin/tmux` | `tmux` | Multiplexer |
| ripgrep | GitHub release → `~/.local/bin/rg` | `ripgrep` | Telescope live grep |
| fd | GitHub release → `~/.local/bin/fd` | `fd-find` → `~/bin/fd` | Telescope find |
| Node.js / npm | Official LTS → `~/.local/opt/node` + `node`/`npm`/`npx` | `nodejs`, `npm` | Mason needs `npm` for **pyright** + **bashls** |
| make / gcc | Xcode CLT | `make`, `gcc` | `telescope-fzf-native` compile |
| JetBrainsMono Nerd Font | `~/Library/Fonts` | `~/.local/share/fonts` | Telescope / file-browser icons (`nvim-web-devicons`) |
| zsh | system (`/bin/zsh`) | `zsh` | Shell |
| git / curl / python3 | system (Xcode CLT) | `git`, `curl`, `python3`, `python3-pip` | installers + aider |

**Icons:** after `--packages`, set your terminal profile font to **JetBrainsMono Nerd Font** (Terminal.app → Settings → Profiles → Font; iTerm2 → Profiles → Text). Without a Nerd Font, file-browser glyphs show as blank boxes.

Downloads are cached in `~/.cache/dotfiles/downloads`. Re-run with `FORCE_PACKAGES=1 ./setup.sh --packages` to refresh user-local binaries (including Alma’s GitHub neovim).

If a previous Alma bootstrap segfaulted during `--nvim`, wipe the half-installed plugin tree and re-sync after upgrading nvim:

```bash
rm -rf ~/.local/share/nvim/lazy ~/.local/state/nvim/lazy
./setup.sh --packages --nvim
```

### AI tools (`./setup.sh --ai`)

| Tool | Install method | Binary location | Auth |
|------|----------------|-----------------|------|
| **Cursor Agent CLI** | `curl -fsS https://cursor.com/install \| bash` | `~/.local/bin/cursor-agent` (+ `agent`) | `CURSOR_API_KEY` or `agent login` |
| **grok** (xAI Grok Build CLI) | `curl -fsSL https://x.ai/cli/install.sh \| bash` | `~/.grok/bin/grok` (+ `~/.local/bin/grok`) | `XAI_API_KEY` or `grok login` |
| **aider** | `pip install --user aider-install` → `aider-install` | `~/.local/bin/aider` | `XAI_API_KEY` for `xai/*` models |

Already-present binaries are skipped (idempotent).

**Name clash:** both Cursor and grok ship a binary called `agent`. `--ai` installs **Cursor first**, then grok, then points `~/.local/bin/agent` back at Cursor. Use `grok` for xAI and `agent` / `cursor-agent` for Cursor.

**macOS pip path:** Apple CLT Python puts `aider-install` under `~/Library/Python/*/bin`; `setup.sh` and `zshrc` put that on `PATH`.

### Symlinks (`./setup.sh` / `--links`)

| In repo | On disk |
|---------|---------|
| `zshrc` | `~/.zshrc` |
| `zprofile` | `~/.zprofile` (login PATH after macOS `path_helper`) |
| `zpath` | `~/.zpath` (shared PATH + secrets) |
| `bashrc` | `~/.bashrc` (Alma/bash: PATH + secrets) |
| `profile` | `~/.profile` (bash login shells) |
| `tmux.conf` | `~/.tmux.conf` |
| `gitignore` | `~/.gitignore` (+ `core.excludesFile` if unset) |
| `nvim/` | `~/.config/nvim` |
| `scripts/dothelp` | `~/.local/bin/dothelp` (+ `cheat` / shell fallback) |

### Secrets (`./setup.sh --keys`)

| File | Contents |
|------|----------|
| `~/.config/dotfiles/secrets.env` | `export XAI_API_KEY=…` and/or `export CURSOR_API_KEY=…` (mode `600`) |

Sourced automatically by `~/.zpath` (zsh) and by `~/.profile` / `~/.bashrc` (bash — common on Alma until `chsh -s $(which zsh)`). **Never committed.** Template: `secrets.env.example`.

After `--keys`, either `source ~/.config/dotfiles/secrets.env` in the current shell or open a new login shell. Verify with `grok models` (should print `You are using XAI_API_KEY`) and `agent models`. `agent status` saying “Not logged in” only means no browser session — API-key auth still works.

### Neovim plugins (`./setup.sh --nvim` / first launch)

Managed by **lazy.nvim** under `~/.local/share/nvim/lazy/` (not git submodules):

- telescope.nvim + file-browser + fzf-native  
- nvim-cmp + LuaSnip  
- mason.nvim + nvim-lspconfig (pyright, lua_ls, bashls)  
- vim-airline  
- vim-solidity  

Language servers download via **Mason** on first LSP use (`:Mason`). **pyright** and **bash-language-server** require `npm` on `PATH` (installed by `--packages`). `lua-language-server` is a binary and does not need Node.

---

## API keys

### First-time setup

`--all` includes `--keys`. You will be prompted (input hidden) for:

1. **xAI API key** — [console.x.ai](https://console.x.ai/) — used by `grok` and `aider --model xai/…`
2. **Cursor API key** — [Cursor Dashboard → API Keys](https://cursor.com/dashboard?tab=api-keys) — used by `agent`

Press **Enter** to skip a key. Each entered key is checked **before** it is saved:

1. **Format** — e.g. a single `xai-…` prefix (rejects multi-paste), length, no spaces  
2. **Live API** — xAI `GET /v1/api-key`, Cursor `GET /v1/me` (and fallbacks)

If a check fails you are asked to **[t]ry again**, **[s]kip for now**, or **[k]eep** the previous value (when one exists). Invalid keys are **not** written silently.

### Refresh / renew keys later

```bash
./setup.sh --keys
```

If a key is already set (from the secrets file or the environment), the prompt shows a masked value (`xai-…Ab12`) and **Enter keeps it** only after it still passes the same checks; typing a new value replaces it.

Manual edit:

```bash
${EDITOR:-nvim} ~/.config/dotfiles/secrets.env
chmod 600 ~/.config/dotfiles/secrets.env
exec zsh   # reload
```

### Using the tools

Exact command names (after `exec zsh` or a new Terminal window):

```bash
nvim                          # Neovim (NOT "neovim"; vi/vim are aliased)
grok                          # xAI Grok Build TUI
agent                         # Cursor Agent CLI (NOT "cursor" — that is the GUI app)
cursor-agent                  # same binary as agent
aider --model xai/grok-4      # aider with Grok (needs XAI_API_KEY)

# Optional browser login instead of / in addition to API keys:
grok login
agent login
```

If `command not found`: run `exec zsh` (or open a new Terminal tab) so `~/.zprofile` / `~/.zshrc` refresh `PATH`. Check with `command -v nvim grok agent`.

---

## Layout

```
├── setup.sh              # phased bootstrap
├── README.md
├── cheatsheet.txt        # commands/shortcuts (source for README + dothelp)
├── scripts/dothelp       # CLI: dothelp [setup|shell|tmux|nvim|ai]
├── zshrc                 # interactive shell
├── zprofile              # login shell PATH (macOS)
├── zpath                 # shared PATH + secrets
├── bashrc                # Alma/bash: PATH + secrets
├── profile               # bash login: PATH + secrets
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

## Commands & shortcuts

Single source of truth: [`cheatsheet.txt`](cheatsheet.txt). On the command line (after `./setup.sh` / `--links`):

```bash
dothelp              # everything
dothelp nvim         # one context
dothelp tmux ai      # several
dothelp -l           # list contexts: setup shell tmux nvim ai
cheat nvim           # alias → dothelp
```

### setup

| Command | Action |
|---------|--------|
| `./setup.sh` | Symlinks only |
| `./setup.sh --packages` | Install deps |
| `./setup.sh --ai` | grok + Cursor agent + aider |
| `./setup.sh --keys` | API keys → `~/.config/dotfiles/secrets.env` |
| `./setup.sh --nvim` | Lazy plugin sync |
| `./setup.sh --all` | Full bootstrap |
| `./setup.sh --backup` / `--revert` | Snapshot / undo |
| `source ~/.config/dotfiles/secrets.env` | Load keys in current shell |
| `dothelp` `[context]` | This cheatsheet |

### shell

| Command | Action |
|---------|--------|
| `exec zsh` | Reload after bootstrap / keys |
| `vi` / `vim` | → `nvim` |
| `ll` / `la` / `l` | Common `ls` aliases |
| `agent` / `cursor-agent` | Cursor Agent CLI |
| `~/.zshrc.local` | Machine-local overrides |

### tmux

Prefix is **Ctrl-b**.

| Key | Action |
|-----|--------|
| `prefix` `h`/`j`/`k`/`l` | Select pane |
| `Alt-h`/`j`/`k`/`l` | Resize pane |
| `prefix` `\|` / `-` | Split vertical / horizontal (cwd) |
| `prefix` `c` | New window (cwd) |
| `prefix` `[` then `v`/`y` | Copy-mode select / yank (clipboard) |
| `prefix` `r` | Reload `tmux.conf` |

### nvim

Leader is **`,`**.

| Key | Action |
|-----|--------|
| `,m` | File browser (Telescope) |
| `Ctrl-p` / `,ff` | Find files |
| `,fg` / `,fb` / `,fh` | Live grep / buffers / help |
| `,td` | TODO/FIXME grep |
| `Ctrl-h`/`j`/`k`/`l` | Windows |
| `,t` | New tab |
| `,f` / `,F` | Fold toggle |
| `,` `Space` | Clear search highlight |
| `gd` / `K` / `,rn` / `,ca` | LSP def / hover / rename / action |
| `[d` / `]d` | Diagnostics |
| `Ctrl-n`/`p` / `Tab` / `Enter` | Completion |
| `:Lazy sync` / `:Mason` | Plugins / language servers |

### ai

| Command | Action |
|---------|--------|
| `grok` / `grok models` | Grok TUI / list models (`XAI_API_KEY`) |
| `grok login` / `--device-auth` | Browser / SSH device login |
| `agent` / `agent models` | Cursor agent / list models (`CURSOR_API_KEY`) |
| `agent status` | Browser-login status only (API key is separate) |
| `aider --model xai/grok-4` | Aider + Grok |

---

## Platforms

**macOS:** User-local binaries for tmux / Neovim / rg / fd (`~/.local`). System zsh, git, curl, python3 (Xcode CLT). Official curl installers for grok/Cursor; pip/`aider-install` for aider. Homebrew is **not required**; if it exists, `zshrc` still loads it but **re-prepends** `~/.local/bin` so per-user tools win on multi-user machines.

**Alma / RHEL-like:** `dnf`/`yum` for OS packages (including `python3`/`pip`). Same curl installers for grok/Cursor. `fd-find` may ship as `fdfind`; `--packages` links `~/bin/fd` when needed.

Machine-specific shell tweaks: **`~/.zshrc.local`** (sourced if present; not in git).

---

## Optional next steps

- Source **zsh-autosuggestions** / **zsh-syntax-highlighting** from `~/.zshrc.local` if you install them yourself (dnf, or a personal clone under `~/.zsh`)
- Add more Mason servers (`:MasonInstall …`)
- Prefer interactive login (`grok login` / `agent login`) on personal machines; keep API keys for SSH/CI/automation
