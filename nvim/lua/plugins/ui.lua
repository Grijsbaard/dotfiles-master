-- Statusline; molokai ships in nvim/colors/ (no Pathogen needed)

return {
  {
    "vim-airline/vim-airline",
    dependencies = { "vim-airline/vim-airline-themes" },
    lazy = false,
    priority = 900,
    init = function()
      -- Nerd Font from ./setup.sh --packages (JetBrainsMono Nerd Font)
      vim.g.airline_powerline_fonts = 1
    end,
    config = function()
      vim.cmd.colorscheme("molokai")
      pcall(function()
        require("nvim-web-devicons").setup({
          color_icons = true,
          default = true,
          strict = true,
        })
      end)
    end,
  },
}
