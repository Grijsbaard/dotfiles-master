-- File icons for Telescope / file browser (needs a Nerd Font in the terminal)

return {
  {
    "nvim-tree/nvim-web-devicons",
    lazy = false,
    priority = 950,
    opts = {
      color_icons = true,
      default = true,
      strict = true,
    },
    config = function(_, opts)
      require("nvim-web-devicons").setup(opts)
      -- Colorscheme clears highlight groups; re-apply icons after molokai loads.
      vim.api.nvim_create_autocmd("ColorScheme", {
        group = vim.api.nvim_create_augroup("dotfiles_devicons", { clear = true }),
        callback = function()
          require("nvim-web-devicons").setup(opts)
        end,
      })
    end,
  },
}
