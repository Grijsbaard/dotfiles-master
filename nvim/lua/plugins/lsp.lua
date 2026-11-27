-- LSP + Mason (replaces deoplete / deoplete-jedi)
-- Nvim 0.11+: vim.lsp.config / vim.lsp.enable (no require('lspconfig') framework)
-- Older Nvim (e.g. some Alma packages): fall back to legacy lspconfig.setup

return {
  {
    "williamboman/mason.nvim",
    -- Do not use build = ":MasonUpdate": headless Lazy! sync on Alma/older
    -- builds often fails with "Failed to update registries: table: …" and can
    -- segfault nvim. Registry refresh happens on first :Mason / LSP install.
    -- Only configure via opts so lazy.nvim calls setup() once.
    -- A second require("mason").setup() duplicates registry entries in mason.log.
    opts = {
      ui = { border = "rounded" },
    },
  },
  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "williamboman/mason.nvim",
      "williamboman/mason-lspconfig.nvim",
    },
    config = function()
      local capabilities = vim.lsp.protocol.make_client_capabilities()
      local ok_cmp, cmp_lsp = pcall(require, "cmp_nvim_lsp")
      if ok_cmp then
        capabilities = cmp_lsp.default_capabilities(capabilities)
      end

      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("dotfiles_lsp", { clear = true }),
        callback = function(ev)
          local bufnr = ev.buf
          local map = function(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
          end
          map("n", "gd", vim.lsp.buf.definition, "LSP definition")
          map("n", "gD", vim.lsp.buf.declaration, "LSP declaration")
          map("n", "gr", vim.lsp.buf.references, "LSP references")
          map("n", "K", vim.lsp.buf.hover, "LSP hover")
          map("n", "<leader>rn", vim.lsp.buf.rename, "LSP rename")
          map("n", "<leader>ca", vim.lsp.buf.code_action, "LSP code action")
          map("n", "[d", vim.diagnostic.goto_prev, "Prev diagnostic")
          map("n", "]d", vim.diagnostic.goto_next, "Next diagnostic")
        end,
      })

      local servers = {
        pyright = {},
        bashls = {},
        lua_ls = {
          settings = {
            Lua = {
              diagnostics = { globals = { "vim" } },
              workspace = { checkThirdParty = false },
            },
          },
        },
      }

      require("mason-lspconfig").setup({
        ensure_installed = vim.tbl_keys(servers),
      })

      if vim.lsp.config then
        -- Nvim 0.11+ / current nvim-lspconfig
        for name, opts in pairs(servers) do
          opts.capabilities = capabilities
          vim.lsp.config(name, opts)
          vim.lsp.enable(name)
        end
      else
        -- Legacy framework (Nvim < 0.11)
        local lspconfig = require("lspconfig")
        for name, opts in pairs(servers) do
          opts.capabilities = capabilities
          lspconfig[name].setup(opts)
        end
      end
    end,
  },
}
