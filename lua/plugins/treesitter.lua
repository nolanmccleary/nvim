return {
  {
    "nvim-treesitter/nvim-treesitter",
    lazy  = false,
    build = ":TSUpdate",
    config = function()
      require("nvim-treesitter").setup({
        install_dir = vim.fn.stdpath("data") .. "/site",
      })
      require("nvim-treesitter").install({
        "c", "cpp", "python", "lua", "rust",
        "verilog", "systemverilog",
        "make", "cmake",
      })

      -- The main branch has no highlight={enable=true}; highlighting must be
      -- started per buffer.
      vim.api.nvim_create_autocmd("FileType", {
        pattern = {
          "c", "cpp", "python", "lua", "rust",
          "verilog", "systemverilog",
          "make", "cmake",
        },
        callback = function()
          pcall(vim.treesitter.start)
        end,
      })
    end,
  },
}
