-- Stock nvim echoes server messages (e.g. rust-analyzer workspace warnings)
-- to the cmdline with a trailing newline, so every one blocks on a
-- "Press ENTER" prompt. Route them through vim.notify instead, which fidget
-- renders as non-blocking popups. Review past messages with :Fidget history.
vim.lsp.handlers["window/showMessage"] = function(_, params, ctx)
  local client = vim.lsp.get_client_by_id(ctx.client_id)
  local name = client and client.name or ("lsp id=" .. ctx.client_id)
  local level = ({
    vim.log.levels.ERROR,
    vim.log.levels.WARN,
    vim.log.levels.INFO,
    vim.log.levels.DEBUG,
  })[params.type] or vim.log.levels.INFO
  vim.notify(("[%s] %s"):format(name, params.message), level)
  return params
end

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local opts = { buffer = args.buf, silent = true, noremap = true }
    vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)

    -- Open the definition in a vertical split. The split is created from the
    -- current window (so it shows this same file) and focus moves into it
    -- before jumping, meaning the new pane holds the definition and a plain
    -- `:q` right after closes it and returns you here.
    local function def_split(side)
      return function()
        local sr = vim.o.splitright
        vim.o.splitright = (side == "right")
        vim.cmd("vsplit")
        vim.o.splitright = sr
        vim.lsp.buf.definition()
      end
    end
    vim.keymap.set("n", "gsl", def_split("right"), opts) -- split def on the RHS
    vim.keymap.set("n", "gsk", def_split("left"),  opts) -- split def on the LHS

    vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
    vim.keymap.set("n", "gi", vim.lsp.buf.implementation, opts)
    vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
    vim.keymap.set("n", "K",  vim.lsp.buf.hover, opts)
  end,
})

local cmp = require("cmp")
local luasnip = require("luasnip")

cmp.setup({
  snippet = {
    expand = function(args)
      luasnip.lsp_expand(args.body)
    end,
  },

  mapping = cmp.mapping.preset.insert({

    ["<Tab>"] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.select_next_item()
      elseif luasnip.expand_or_locally_jumpable() then
        luasnip.expand_or_jump()
      else
        fallback()
      end
    end, { "i", "s" }),

    ["<S-Tab>"] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.select_prev_item()
      elseif luasnip.locally_jumpable(-1) then
        luasnip.jump(-1)
      else
        fallback()
      end
    end, { "i", "s" }),

    ["<CR>"] = cmp.mapping.confirm({ select = true }),
  }),

  sources = cmp.config.sources({
    { name = "nvim_lsp" },
    { name = "luasnip" },
  }, {
    { name = "buffer" },
    { name = "path" },
  }),
})

local capabilities = require("cmp_nvim_lsp").default_capabilities()

vim.lsp.config("*", {
  capabilities = capabilities,
})

vim.lsp.config("slang-server", {
  cmd = { vim.fn.stdpath("data") .. "/slang-server/build/bin/slang-server" },
  root_markers = { ".git", ".slang" },
  filetypes = {
    "systemverilog",
    "verilog",
  },
})


vim.filetype.add({
  extension = { typ = "typst" },
})

vim.lsp.config("tinymist", {
  cmd = { "tinymist" },
  filetypes = { "typst" },
  root_markers = { ".git" },
  capabilities = capabilities,
})


vim.lsp.config("clangd", {
  cmd = {
    "clangd",
    "--background-index",
    "--clang-tidy",
    "--header-insertion=never",
    "--completion-style=detailed",
    "--function-arg-placeholders",
    "--pch-storage=memory",
    "-j=4",
  },
  capabilities = capabilities,
})


vim.lsp.config("asm-lsp", {
  cmd = { "asm-lsp" },
  filetypes = { "asm", "nasm" },
  root_markers = { ".asm-lsp.toml", ".git" },
  capabilities = capabilities,
})


vim.lsp.config("rust-analyzer", {
  cmd = { vim.fn.expand("~/.cargo/bin/rust-analyzer") },
  filetypes = { "rust" },
  root_markers = { "Cargo.toml", "Cargo.lock", ".git" },
  capabilities = capabilities,
})


vim.lsp.config("ts_ls", {
  cmd = { "typescript-language-server", "--stdio" },
  filetypes = {
    "javascript",
    "javascriptreact",
    "javascript.jsx",
    "typescript",
    "typescriptreact",
    "typescript.tsx",
  },
  root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
  capabilities = capabilities,
})


vim.lsp.enable("ts_ls")
vim.lsp.enable("rust-analyzer")
vim.lsp.enable("asm-lsp")
vim.lsp.enable("tinymist")
vim.lsp.enable("slang-server")
vim.lsp.enable("hls")
vim.lsp.enable("bashls")
vim.lsp.enable("lua_ls")
vim.lsp.enable("pyright")
vim.lsp.enable("clangd")
