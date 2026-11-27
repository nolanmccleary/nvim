return {
  {
    "Julian/lean.nvim",
    ft = "lean",
    dependencies = {
      "neovim/nvim-lspconfig",
      "nvim-lua/plenary.nvim",
    },
    config = function()
      -- lean.nvim starts the Lean language server itself (via the toolchain
      -- elan puts on PATH), so leanls is NOT configured in lsp.lua or Mason.
      -- Feed it the same nvim-cmp capabilities every other server gets.
      require("lean").setup({
        mappings = true,
        lsp = {
          capabilities = require("cmp_nvim_lsp").default_capabilities(),
        },
      })
    end,
  },
}
