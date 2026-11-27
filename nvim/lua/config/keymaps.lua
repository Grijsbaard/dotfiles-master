-- Keymaps that do not depend on plugins.
-- Telescope / LSP maps live with those plugins.

local map = vim.keymap.set

-- Very-magic search (old vimrc)
map({ "n", "v" }, "/", "/\\v", { desc = "Very-magic search" })

map("n", "<leader>t", "<cmd>tabnew<cr>", { desc = "New tab" })
map("v", "<leader>t", "<esc><cmd>tabnew<cr>", { desc = "New tab" })
map("n", "<leader><space>", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })

-- Window navigation
map("n", "<C-h>", "<C-w>h", { desc = "Window left" })
map("n", "<C-j>", "<C-w>j", { desc = "Window down" })
map("n", "<C-k>", "<C-w>k", { desc = "Window up" })
map("n", "<C-l>", "<C-w>l", { desc = "Window right" })

-- Folds
map("n", "<leader>f", "za", { desc = "Toggle fold" })
map("n", "<leader>F", "zA", { desc = "Toggle fold recursively" })

-- Keep visual indent
map("v", "<", "<gv", { desc = "Indent left" })
map("v", ">", ">gv", { desc = "Indent right" })

vim.cmd("iabbrev teh the")
