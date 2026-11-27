# Dotfiles

Personal environment for **macOS** and **Alma Linux** (RHEL-like): **zsh**, **tmux**, **Neovim**, plus AI CLIs (**grok**, **Cursor agent**, **aider**).

| Area | Stack |
|------|--------|
| Shell | zsh (`zshrc`), vi-mode line editing |
| Multiplexer | tmux (`tmux.conf`), vi keys, OS clipboard |
| Editor | Neovim (`nvim/`), **lazy.nvim** |
| Completion | **nvim-cmp** + LSP (**Mason**) |
| Navigation | **Telescope** (file browser + find/grep) |
| AI CLIs | **grok** (xAI), **agent** (Cursor), **aider** |

Shell aliases map `vi` / `vim` → `nvim`.

**Cheat sheet:** `dothelp` (or `cheat`) — all shortcuts by context; full tables in [Commands & shortcuts](#commands--shortcuts).

---

## Quick start

```bash
git clone <this-repo> ~/dotfiles
cd ~/dotfiles

./setup.sh --all                   # packages → ai → links → keys → nvim
chsh -s "$(command -v zsh)"        # once per machine
exec zsh
```

Or step by step:

```bash
./setup.sh --packages   # macOS: ~/.local bins; Alma: dnf + ~/.local nvim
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
| `FORCE_PACKAGES=1` | Re-download user-local binaries even if present |

Re-running is safe: correct symlinks are left alone; conflicts go to `~/dotfiles_old/`.

### Backup & revert

Before any mutating phase, `setup.sh` snapshots home configs into:

```text
~/.config/dotfiles/backups/<timestamp>/
~/.config/dotfiles/backups/latest   → most recent
```

```bash
./setup.sh --backup
./setup.sh --revert
./setup.sh --revert ~/.config/dotfiles/backups/<timestamp>
```

**`--revert` removes:** user-local bins under `~/.local` (nvim, tmux, rg, fd, node, …), grok, Cursor agent, aider, Neovim plugin data, download cache, and `secrets.env`. It restores prior configs from the snapshot (or `~/dotfiles_old`).

**`--revert` does not:** delete this git clone, uninstall Alma/RHEL `dnf`/`yum` packages, or touch `~/.zshrc.local`.

---

## What gets installed

### Dependencies (`./setup.sh --packages`)

**macOS** installs per-user binaries under `~/.local` (Homebrew not required). **Alma** uses `dnf`/`yum` for OS packages and the same GitHub neovim tarball under `~/.local`.

| Tool | macOS | Alma / RHEL | Why |
|------|-------|-------------|-----|
| Neovim | GitHub `stable` → `~/.local` | GitHub `stable` → `~/.local` | Editor |
| tmux | [tmux-builds](https://github.com/tmux/tmux-builds) → `~/.local/bin/tmux` | `tmux` | Multiplexer |
| ripgrep | GitHub release → `~/.local/bin/rg` | `ripgrep` | Telescope live grep |
| fd | GitHub release → `~/.local/bin/fd` | `fd-find` → `~/bin/fd` | Telescope find |
| Node.js / npm | Official LTS → `~/.local` | `nodejs`, `npm` | Mason (pyright, bashls) |
| make / gcc | Xcode CLT | `make`, `gcc` | telescope-fzf-native |
| JetBrainsMono Nerd Font | `~/Library/Fonts` | `~/.local/share/fonts` | File-browser icons |
| zsh | system (`/bin/zsh`) | `zsh` | Shell |
| git / curl / python3 | system (Xcode CLT) | `git`, `curl`, `python3`, `python3-pip` | Installers + aider |

After `--packages`, set the terminal font to **JetBrainsMono Nerd Font**.

Downloads cache in `~/.cache/dotfiles/downloads`. Refresh with `FORCE_PACKAGES=1 ./setup.sh --packages`.

### AI tools (`./setup.sh --ai`)

| Tool | Install method | Binary location | Auth |
|------|----------------|-----------------|------|
| **Cursor Agent CLI** | `curl -fsS https://cursor.com/install \| bash` | `~/.local/bin/cursor-agent` (+ `agent`) | `CURSOR_API_KEY` or `agent login` |
| **grok** | `curl -fsSL https://x.ai/cli/install.sh \| bash` | `~/.grok/bin/grok` (+ `~/.local/bin/grok`) | `XAI_API_KEY` or `grok login` |
| **aider** | `pip install --user aider-install` → `aider-install` | `~/.local/bin/aider` | `XAI_API_KEY` for `xai/*` models |

Already-present binaries are skipped.

Both Cursor and grok ship a binary named `agent`. `--ai` installs Cursor first, then grok, then points `~/.local/bin/agent` at Cursor. Use `grok` for xAI and `agent` / `cursor-agent` for Cursor.

On macOS, Apple CLT Python puts `aider-install` under `~/Library/Python/*/bin`; `setup.sh` / `zshrc` put that on `PATH`.

### Symlinks (`./setup.sh` / `--links`)

| In repo | On disk |
|---------|---------|
| `zshrc` | `~/.zshrc` |
| `zprofile` | `~/.zprofile` |
| `zpath` | `~/.zpath` (shared PATH + secrets) |
| `bashrc` | `~/.bashrc` |
| `profile` | `~/.profile` |
| `tmux.conf` | `~/.tmux.conf` |
| `gitignore` | `~/.gitignore` (+ `core.excludesFile` if unset) |
| `nvim/` | `~/.config/nvim` |
| `scripts/dothelp` | `~/.local/bin/dothelp` (+ `cheat` alias) |

### Secrets (`./setup.sh --keys`)

| File | Contents |
|------|----------|
| `~/.config/dotfiles/secrets.env` | `export XAI_API_KEY=…` and/or `export CURSOR_API_KEY=…` (mode `600`) |

Sourced by `~/.zpath` (zsh) and `~/.profile` / `~/.bashrc` (bash). **Never committed.** Template: `secrets.env.example`.

After `--keys`, `source ~/.config/dotfiles/secrets.env` or open a new login shell. `grok models` should print `You are using XAI_API_KEY`; `agent models` lists models when `CURSOR_API_KEY` is set. `agent status` reports browser login only — API-key auth is separate.

### Neovim plugins (`./setup.sh --nvim` / first launch)

Managed by **lazy.nvim** under `~/.local/share/nvim/lazy/` (versions pinned in `nvim/lazy-lock.json`):

- telescope.nvim + file-browser + fzf-native
- nvim-cmp + LuaSnip
- mason.nvim + nvim-lspconfig (pyright, lua_ls, bashls)
- vim-airline
- vim-solidity

Language servers install via **Mason** on first LSP use (`:Mason`). **pyright** and **bash-language-server** need `npm` on `PATH`.

---

## API keys

`--all` includes `--keys`. You are prompted (input hidden) for:

1. **xAI API key** — [console.x.ai](https://console.x.ai/) — `grok` and `aider --model xai/…`
2. **Cursor API key** — [Cursor Dashboard → API Keys](https://cursor.com/dashboard?tab=api-keys) — `agent`

Press **Enter** to skip. Each key is checked for **format** and with a **live API** call before save. On failure: **[t]ry again**, **[s]kip**, or **[k]eep** an existing value.

```bash
./setup.sh --keys                                          # refresh later
${EDITOR:-nvim} ~/.config/dotfiles/secrets.env && chmod 600 ~/.config/dotfiles/secrets.env
exec zsh
```

```bash
nvim
grok
agent                         # Cursor Agent CLI
cursor-agent                  # same binary
aider --model xai/grok-4

grok login                    # optional browser login
agent login
```

---

## Layout

```
├── setup.sh
├── README.md
├── cheatsheet.txt        # source for README tables + dothelp
├── scripts/dothelp
├── scripts/migrate-bash-history
├── zshrc
├── zprofile
├── zpath
├── bashrc
├── profile
├── tmux.conf
├── gitignore
├── secrets.env.example
├── vimrc                 # stub
└── nvim/
    ├── init.lua
    ├── lazy-lock.json
    ├── lua/config/
    ├── lua/plugins/
    ├── colors/molokai.vim
    └── ftplugin/
```

---

## Commands & shortcuts

Source of truth: [`cheatsheet.txt`](cheatsheet.txt).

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
| `exec zsh` | Reload shell |
| `vi` / `vim` | → `nvim` |
| `ll` / `la` / `l` | Common `ls` aliases |
| `history` | Full history with timestamps (`yyyy-mm-dd hh:mm`); `history -50` = last 50 |
| `migrate-bash-history` | Import `~/.bash_history` → `~/.zsh_history` |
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
| `agent status` | Browser-login status (API key auth is separate) |
| `aider --model xai/grok-4` | Aider + Grok |

---

## Platforms

**macOS:** User-local binaries under `~/.local`. System zsh, git, curl, python3 (Xcode CLT). Homebrew is optional; if present, `~/.local/bin` is re-prepended so per-user tools win.

**Alma / RHEL-like:** `dnf`/`yum` for OS packages; GitHub neovim under `~/.local`. Same curl installers for grok/Cursor. `fd-find` may ship as `fdfind`; `--packages` links `~/bin/fd` when needed.

Machine-specific tweaks: **`~/.zshrc.local`** (sourced if present; not in git).

---

## Optional next steps

- Source **zsh-autosuggestions** / **zsh-syntax-highlighting** from `~/.zshrc.local` if you install them yourself
- Add more Mason servers (`:MasonInstall …`)
- Prefer interactive login (`grok login` / `agent login`) on personal machines; keep API keys for SSH/CI/automation
