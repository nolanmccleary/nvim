return {
  {
    dir      = "/Users/nolan/projects/verdigris-nvim",
    name     = "verdigris",
    lazy     = false,
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("verdigris")

      vim.api.nvim_set_hl(0, "FlashLabel",   { fg = "#ff0000", bg = "NONE", bold = false })
      vim.api.nvim_set_hl(0, "FlashCurrent", { fg = "#ff0000", bg = "NONE", bold = false })

      -- Re-derived from the verdigris palette: ui/sel for statusline, c.magenta
      -- for the old purples, c.cyan for the old cyan.
      vim.api.nvim_set_hl(0, "StatusLine",      { fg = "#5E8378", bg = "NONE", bold = true })
      vim.api.nvim_set_hl(0, "StatusLineNC",     { fg = "#2B433C", bg = "NONE" })
      vim.api.nvim_set_hl(0, "StatusLineTerm",   { fg = "#5E8378", bg = "NONE", bold = true })
      vim.api.nvim_set_hl(0, "StatusLineTermNC", { fg = "#2B433C", bg = "NONE" })

      vim.api.nvim_set_hl(0, "MsgArea", { fg = "#B380B0" })
      vim.api.nvim_set_hl(0, "ModeMsg", { fg = "#B380B0" })
      vim.api.nvim_set_hl(0, "CmdLine", { fg = "#B380B0" })

      vim.api.nvim_set_hl(0, "LineNr",      { fg = "#6DAAB0" })
      vim.api.nvim_set_hl(0, "LineNrAbove", { fg = "#B380B0" })
      vim.api.nvim_set_hl(0, "LineNrBelow", { fg = "#B380B0" })

      vim.api.nvim_set_hl(0, "ActiveLineNr",   { fg = "#B380B0", bold = true })
      vim.api.nvim_set_hl(0, "InactiveLineNr", { fg = "#405951" })
    end,
  },
}
