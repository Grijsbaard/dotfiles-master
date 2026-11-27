-- Statusline; molokai ships in nvim/colors/ (no Pathogen needed)

return {
  {
    "vim-airline/vim-airline",
    dependencies = { "vim-airline/vim-airline-themes" },
    lazy = false,
    priority = 900,
    init = function()
      vim.g.airline_powerline_fonts = 0
    end,
    config = function()
      vim.cmd.colorscheme("molokai")
    end,
  },
}
