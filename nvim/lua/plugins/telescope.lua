-- Telescope replaces NERDTree + ctrlp
-- <leader>m  → file browser (NERDTree muscle memory)
-- <C-p>      → find files (ctrlp muscle memory)

return {
  {
    "nvim-telescope/telescope.nvim",
    branch = "0.1.x",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-tree/nvim-web-devicons",
      {
        "nvim-telescope/telescope-file-browser.nvim",
        dependencies = {
          "nvim-telescope/telescope.nvim",
          "nvim-lua/plenary.nvim",
          "nvim-tree/nvim-web-devicons",
        },
      },
      {
        "nvim-telescope/telescope-fzf-native.nvim",
        build = "make",
        cond = function()
          -- Needs a C toolchain (Alma: dnf install make gcc via --packages)
          return vim.fn.executable("make") == 1
            and (vim.fn.executable("cc") == 1 or vim.fn.executable("gcc") == 1)
        end,
      },
    },
    cmd = "Telescope",
    keys = {
      {
        "<leader>m",
        function()
          require("telescope").extensions.file_browser.file_browser({
            path = vim.fn.expand("%:p:h"),
            select_buffer = true,
            hijack_netrw = true,
          })
        end,
        desc = "File browser (was NERDTree)",
      },
      {
        "<C-p>",
        function()
          require("telescope.builtin").find_files()
        end,
        desc = "Find files (was ctrlp)",
      },
      {
        "<leader>ff",
        function()
          require("telescope.builtin").find_files()
        end,
        desc = "Find files",
      },
      {
        "<leader>fg",
        function()
          require("telescope.builtin").live_grep()
        end,
        desc = "Live grep",
      },
      {
        "<leader>fb",
        function()
          require("telescope.builtin").buffers()
        end,
        desc = "Buffers",
      },
      {
        "<leader>fh",
        function()
          require("telescope.builtin").help_tags()
        end,
        desc = "Help tags",
      },
      {
        "<leader>td",
        function()
          require("telescope.builtin").grep_string({
            search = "TODO|FIXME|XXX|HACK",
            use_regex = true,
          })
        end,
        desc = "Todo list (was TaskList)",
      },
    },
    config = function()
      local telescope = require("telescope")
      local actions = require("telescope.actions")

      telescope.setup({
        defaults = {
          color_devicons = true,
          mappings = {
            i = {
              ["<C-j>"] = actions.move_selection_next,
              ["<C-k>"] = actions.move_selection_previous,
              ["<Esc>"] = actions.close,
            },
          },
        },
        extensions = {
          file_browser = {
            hijack_netrw = true,
            grouped = true,
            disable_devicons = false,
            -- Nerd Font folder glyph (requires JetBrainsMono Nerd Font from --packages)
            dir_icon = "󰉋",
          },
        },
      })

      pcall(telescope.load_extension, "file_browser")
      pcall(telescope.load_extension, "fzf")
    end,
  },
}
