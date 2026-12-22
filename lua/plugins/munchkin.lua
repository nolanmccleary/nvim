return {
  {
    dir = vim.fn.stdpath("config") .. "/local/munchkin",
    name = "munchkin",
    lazy = false,
    opts = {},
    config = function(_, opts)
      require("munchkin").setup(opts)

      -- Personal lowercase command abbreviations matching pyo.lua style
      for lhs, rhs in pairs({
        minit        = "MunchkinInit",
        mrestart     = "MunchkinRestart",
        ["mrestart!"] = "MunchkinRestart!",
        mstatus      = "MunchkinStatus",
        missue       = "MunchkinIssue",
        minterrogate = "MunchkinInterrogate",
        munchass     = "MunchkinAssess",
        missues      = "MunchkinIssues",
        mboard      = "MunchkinBoard",
        mdiff       = "MunchkinDiff",
        mstage      = "MunchkinStage",
        mprocess    = "MunchkinProcess",
        mapprove    = "MunchkinApprove",
        mreopen     = "MunchkinReopen",
        mtransfer   = "MunchkinTransfer",
        mpause      = "MunchkinPause",
        mresume     = "MunchkinResume",
        mclear      = "MunchkinClear",
        ["mclear!"] = "MunchkinClear!",
      }) do
        vim.cmd(string.format(
          "cnoreabbrev <expr> %s (getcmdtype() == ':' && getcmdline() ==# '%s') ? '%s' : '%s'",
          lhs, lhs, rhs, lhs
        ))
      end
    end,
  },
}
