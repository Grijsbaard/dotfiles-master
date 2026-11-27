-- Core options ported from the old vimrc

local opt = vim.opt

opt.relativenumber = true
opt.number = true
opt.autowrite = true
opt.history = 700
opt.ruler = true
opt.cmdheight = 2
opt.autochdir = false
opt.cursorline = true

opt.hlsearch = true
opt.incsearch = true
opt.ignorecase = true
opt.smartcase = true
opt.showmatch = true
opt.matchtime = 2

opt.autoindent = true
opt.smartindent = true
opt.expandtab = true
opt.smarttab = true
opt.shiftwidth = 4
opt.tabstop = 4
opt.linebreak = true
opt.textwidth = 500

opt.list = true
opt.listchars = { tab = "»»", trail = "·", nbsp = "~" }

opt.laststatus = 2
opt.foldmethod = "syntax"
opt.splitbelow = true
opt.splitright = true
opt.tags = { "./tags", "tags", "./tags;" }

opt.termguicolors = true
opt.background = "dark"
opt.cpoptions:append("$")

-- Clipboard: macOS unnamed; Linux/Wayland unnamedplus
if vim.fn.has("macunix") == 1 then
  opt.clipboard = "unnamed"
elseif vim.fn.has("unnamedplus") == 1 then
  opt.clipboard = "unnamedplus"
else
  opt.clipboard = "unnamed"
end

-- Molokai tweaks (colorscheme applied after plugins load — see plugins/ui.lua)
vim.g.rehash256 = 1
vim.g.molokai_original = 1
