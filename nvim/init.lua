-- Neovim entrypoint (replaces Pathogen + ~/.vimrc for nvim)
-- Plugins are managed by lazy.nvim (no git submodules).

vim.g.mapleader = ","
vim.g.maplocalleader = ","

-- Bootstrap lazy.nvim into the standard data path
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
local uv = vim.uv or vim.loop
if not uv.fs_stat(lazypath) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require("config.options")
require("config.keymaps")
require("config.autocmds")

require("lazy").setup("plugins", {
  change_detection = { notify = false },
  ui = { border = "rounded" },
})
