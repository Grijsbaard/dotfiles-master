local augroup = vim.api.nvim_create_augroup
local autocmd = vim.api.nvim_create_autocmd

-- Save on focus lost (ported from vimrc)
autocmd("FocusLost", {
  group = augroup("pj_autowrite", { clear = true }),
  command = "silent! wa",
})

-- Restore cursor position
autocmd("BufReadPost", {
  group = augroup("pj_restore_cursor", { clear = true }),
  callback = function()
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Caps Lock → Escape via xmodmap (X11 Linux only)
autocmd("VimEnter", {
  group = augroup("pj_xmodmap", { clear = true }),
  once = true,
  callback = function()
    if vim.fn.has("macunix") == 1 then
      return
    end
    if vim.env.DISPLAY == nil or vim.env.DISPLAY == "" then
      return
    end
    if vim.fn.executable("xmodmap") == 0 then
      return
    end
    vim.fn.system({
      "xmodmap",
      "-e",
      "clear Lock",
      "-e",
      "keycode 0x42 = Escape",
    })
  end,
})

-- Soft 80-column marker (magenta match, not a hard rule)
autocmd("BufWinEnter", {
  group = augroup("pj_colorcolumn", { clear = true }),
  callback = function()
    vim.cmd("highlight ColorColumn ctermbg=magenta guibg=#FF00FF")
    pcall(vim.fn.matchadd, "ColorColumn", "\\%80v", 100)
  end,
})

-- Blink current search match (ported HLNext)
local function hl_next(blinktime)
  vim.cmd("highlight BlackOnYellow ctermfg=Black ctermbg=yellow guifg=#000000 guibg=#FFFF00")
  local pattern = vim.fn.getreg("/")
  if pattern == "" then
    return
  end
  local target = "\\c\\%#" .. pattern
  local blinks = 3
  local step = math.floor((blinktime / (2 * blinks)) * 1000)
  for _ = 1, blinks do
    local id = vim.fn.matchadd("BlackOnYellow", target, 101)
    vim.cmd("redraw")
    vim.cmd("sleep " .. step .. "m")
    pcall(vim.fn.matchdelete, id)
    vim.cmd("redraw")
    vim.cmd("sleep " .. step .. "m")
  end
end

vim.keymap.set("n", "n", function()
  vim.cmd("normal! n")
  hl_next(0.5)
end, { silent = true, desc = "Next match (blink)" })

vim.keymap.set("n", "N", function()
  vim.cmd("normal! N")
  hl_next(0.5)
end, { silent = true, desc = "Prev match (blink)" })
