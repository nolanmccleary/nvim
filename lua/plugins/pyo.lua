return {
  {
    dir  = vim.fn.stdpath("config") .. "/local/pyo.nvim",
    name = "pyo.nvim",
    lazy = false,
    opts = {
      cache = true,
      auto_start = "on_open",
      dirty_on_execute = false,
      latex = {
        inline_default_scale = 0.75,
      },
      keymaps = {
        toggle_view = "<leader>mr",
      },
    },
    config = function(_, opts)
      require("pyo").setup(opts)

      -- Personal lowercase command abbreviations (official plugin only defines :J*)
      for lhs, rhs in pairs({
        jstart     = "Jstart",
        jstop      = "Jstop",
        jclear     = "Jclear",
        jinterrupt = "Jinterrupt",
        jrestart   = "Jrestart",
        jinstall   = "Jinstall",
        jr         = "Jr",
        ["jr!"]    = "Jr!",
        ja         = "Ja",
        jview      = "Jview",
        jsl        = "Jsl",
        jsi        = "Jsi",
        jf         = "Jf",
      }) do
        vim.cmd(string.format(
          "cnoreabbrev <expr> %s (getcmdtype() == ':' && getcmdline() ==# '%s') ? '%s' : '%s'",
          lhs, lhs, rhs, lhs
        ))
      end
    end,
  },
}
