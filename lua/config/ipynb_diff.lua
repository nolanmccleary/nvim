-- Git diff & hunk helper for .ipynb files managed by pyo.nvim:
-- Uses Neovim's built-in vim.diff on Git's base JSON converted to pyo
-- percent-format Python, powering <leader>gd, <leader>gr, <leader>gp, ]h/[h,
-- and live GitSigns gutter marks.

local M = {}

local NS_SIGNS = vim.api.nvim_create_namespace("pyo_ipynb_git_signs")
local autocmds_ready = false

-- src_buf -> { repo_root = str, rel = str, base_lines = string[], timer = uv_timer_t|nil }
local cache = {}

function M.is_pyo_diff_buf(buf)
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  return vim.api.nvim_buf_get_name(buf):match("^pyo%-diff://") ~= nil
end

local function git_run(args)
  local res = vim.system(args, { text = true }):wait()
  return res.code == 0, res.stdout or "", res.stderr or ""
end

local function wipe_named_buf(name)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(b) and vim.api.nvim_buf_get_name(b) == name then
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
  end
end

local function stop_timer(entry)
  if entry and entry.timer then
    pcall(function()
      entry.timer:stop()
      entry.timer:close()
    end)
    entry.timer = nil
  end
end

local function get_ipynb_state(buf)
  local ok_pb, pbuf_mod = pcall(require, "pyo.buffer")
  if not ok_pb then
    return nil, nil
  end
  local st = pbuf_mod.get_state(buf)
  if not st or st.kind ~= "ipynb" then
    return nil, nil
  end
  return st, pbuf_mod
end

local function refresh_base(src_buf)
  local st = get_ipynb_state(src_buf)
  if not st then
    return nil, "not a pyo .ipynb buffer"
  end

  local abs_path = vim.fn.fnamemodify(st.filepath or vim.api.nvim_buf_get_name(st.bufnr), ":p")
  local dir = vim.fn.fnamemodify(abs_path, ":h")

  local ok_top, top_out = git_run({ "git", "-C", dir, "rev-parse", "--show-toplevel" })
  if not ok_top then
    cache[src_buf] = nil
    return nil, "not inside a git repository"
  end
  local repo_root = vim.trim(top_out):gsub("/+$", "")

  local ok_ls, ls_out = git_run({ "git", "-C", repo_root, "ls-files", "--full-name", "--", abs_path })
  local rel = ok_ls and vim.trim(ls_out) or ""
  if rel == "" then
    local norm_abs = vim.fs.normalize(abs_path)
    local norm_root = vim.fs.normalize(repo_root) .. "/"
    if norm_abs:sub(1, #norm_root) == norm_root then
      rel = norm_abs:sub(#norm_root + 1)
    else
      rel = vim.fn.fnamemodify(abs_path, ":t")
    end
  end

  local ok_show, raw_json = git_run({ "git", "-C", repo_root, "show", ":0:" .. rel })
  if not ok_show then
    ok_show, raw_json = git_run({ "git", "-C", repo_root, "show", "HEAD:" .. rel })
  end
  if not ok_show then
    cache[src_buf] = nil
    return nil, "no base revision in index or HEAD for " .. rel
  end

  local nb_mod = require("pyo.notebook")
  local nb, err = nb_mod.parse_ipynb(raw_json)
  if not nb then
    cache[src_buf] = nil
    return nil, "failed to parse base notebook: " .. tostring(err)
  end
  local base_lines = nb_mod.to_plaintext(nb)

  local entry = cache[src_buf] or {}
  entry.repo_root = repo_root
  entry.rel = rel
  entry.base_lines = base_lines
  entry.base_raw_json = raw_json
  cache[src_buf] = entry
  return entry, nil
end

local function lines_equal(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then
    return false
  end
  for i = 1, #a do
    if a[i] ~= b[i] then
      return false
    end
  end
  return true
end

--- Compute vim.diff hunk tuples { start_b, count_b, start_c, count_c } from line lists.
---@param base_lines string[]
---@param cur_lines string[]
---@return table[]
function M.compute_hunks(base_lines, cur_lines)
  local base_str = (#base_lines > 0) and (table.concat(base_lines, "\n") .. "\n") or ""
  local cur_str = (#cur_lines > 0) and (table.concat(cur_lines, "\n") .. "\n") or ""
  return vim.diff(base_str, cur_str, { result_type = "indices" }) or {}
end

local function set_sign(bufnr, row0, text, hl)
  local total = vim.api.nvim_buf_line_count(bufnr)
  if row0 < 0 or row0 >= total then
    return
  end
  pcall(vim.api.nvim_buf_set_extmark, bufnr, NS_SIGNS, row0, 0, {
    sign_text = text,
    sign_hl_group = hl,
    priority = 6,
  })
end

--- Recompute and render GitSigns gutter marks on an .ipynb plaintext buffer.
---@param src_buf integer
---@param reload_base? boolean
function M.update_signs(src_buf, reload_base)
  if not src_buf or not vim.api.nvim_buf_is_valid(src_buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(src_buf, NS_SIGNS, 0, -1)

  local st = get_ipynb_state(src_buf)
  if not st or st.bufnr ~= src_buf then
    return
  end

  local entry = cache[src_buf]
  if reload_base or not entry or not entry.base_lines then
    entry = refresh_base(src_buf)
  end
  if not entry or not entry.base_lines then
    vim.b[src_buf].gitsigns_status_dict = nil
    return
  end

  local cur_lines = vim.api.nvim_buf_get_lines(src_buf, 0, -1, false)
  local hunks = M.compute_hunks(entry.base_lines, cur_lines)
  local added, changed, removed = 0, 0, 0
  for _, h in ipairs(hunks) do
    local count_b, start_c, count_c = h[2], h[3], h[4]
    if count_c == 0 then
      removed = removed + count_b
      if start_c == 0 then
        set_sign(src_buf, 0, "‾", "GitSignsDelete")
      else
        set_sign(src_buf, start_c - 1, "▁", "GitSignsDelete")
      end
    elseif count_b == 0 then
      added = added + count_c
      for row = start_c, start_c + count_c - 1 do
        set_sign(src_buf, row - 1, "┃", "GitSignsAdd")
      end
    else
      local min_c = math.min(count_b, count_c)
      changed = changed + min_c
      if count_c > count_b then
        added = added + (count_c - count_b)
      elseif count_b > count_c then
        removed = removed + (count_b - count_c)
      end
      for row = start_c, start_c + count_c - 1 do
        set_sign(src_buf, row - 1, "┃", "GitSignsChange")
      end
    end
  end
  vim.b[src_buf].gitsigns_status_dict = {
    added = added,
    changed = changed,
    removed = removed,
  }
end

local function schedule_signs(src_buf)
  local entry = cache[src_buf]
  if entry then
    stop_timer(entry)
  else
    entry = {}
    cache[src_buf] = entry
  end
  local timer = vim.uv.new_timer()
  if not timer then
    return
  end
  entry.timer = timer
  timer:start(150, 0, vim.schedule_wrap(function()
    if entry.timer == timer then
      stop_timer(entry)
    end
    if vim.api.nvim_buf_is_valid(src_buf) then
      M.update_signs(src_buf, false)
    end
  end))
end

--- Register autocmds so .ipynb buffers get live GitSigns gutter marks.
function M.setup_autocmds()
  if autocmds_ready then
    return
  end
  autocmds_ready = true

  local aug = vim.api.nvim_create_augroup("PyoIpynbGitSigns", { clear = true })

  vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
    group = aug,
    callback = function(args)
      local bufnr = args.buf
      local st = get_ipynb_state(bufnr)
      if st and st.bufnr == bufnr then
        M.update_signs(bufnr, true)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufWritePost", {
    group = aug,
    callback = function(args)
      local bufnr = args.buf
      local st = get_ipynb_state(bufnr)
      if not st or st.bufnr ~= bufnr then
        return
      end
      local entry = cache[bufnr]
      if entry and entry.reverted_to_base and type(entry.base_raw_json) == "string" then
        local cur_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
        local cur_ser = require("pyo.notebook").serialize_ipynb(st.nb)
        if lines_equal(cur_lines, entry.base_lines) and cur_ser == entry.reverted_snapshot then
          local path = st.filepath
          if type(path) == "string" and path ~= "" then
            local f = io.open(path, "wb")
            if f then
              f:write(entry.base_raw_json)
              f:close()
            end
          end
        end
        entry.reverted_to_base = false
        entry.reverted_snapshot = nil
      end
      M.update_signs(bufnr, true)
    end,
  })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = aug,
    callback = function(args)
      local bufnr = args.buf
      local st = get_ipynb_state(bufnr)
      if st and st.bufnr == bufnr then
        if cache[bufnr] then
          cache[bufnr].reverted_to_base = false
          cache[bufnr].reverted_snapshot = nil
        end
        schedule_signs(bufnr)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufUnload", {
    group = aug,
    callback = function(args)
      local entry = cache[args.buf]
      if entry then
        stop_timer(entry)
        cache[args.buf] = nil
      end
    end,
  })
end

--- Resolve diff/hunk context for win (either LHS pyo-diff:// or RHS/standalone .ipynb).
---@param win? integer
---@param reload_base? boolean
function M.resolve_context(win, reload_base)
  win = (win and vim.api.nvim_win_is_valid(win)) and win or vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_win_get_buf(win)

  local side = nil
  local src_buf = nil
  local work_win = nil
  local lhs_win = nil

  if M.is_pyo_diff_buf(cur_buf) then
    side = "lhs"
    lhs_win = win
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.wo[w].diff then
        local b = vim.api.nvim_win_get_buf(w)
        local st = get_ipynb_state(b)
        if st and st.bufnr == b then
          src_buf = b
          work_win = w
          break
        end
      end
    end
  else
    local st = get_ipynb_state(cur_buf)
    if st then
      side = "rhs"
      src_buf = st.bufnr
      work_win = (vim.api.nvim_win_get_buf(win) == src_buf) and win or nil
      if vim.wo[win].diff then
        for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          if w ~= win and vim.wo[w].diff and M.is_pyo_diff_buf(vim.api.nvim_win_get_buf(w)) then
            lhs_win = w
            break
          end
        end
      end
    end
  end

  if not src_buf then
    return nil
  end

  local entry = cache[src_buf]
  if reload_base or not entry or not entry.base_lines then
    local err
    entry, err = refresh_base(src_buf)
    if not entry then
      return {
        side = side,
        src_buf = src_buf,
        work_win = work_win,
        lhs_win = lhs_win,
        error = err,
      }
    end
  end

  local cur_lines = vim.api.nvim_buf_get_lines(src_buf, 0, -1, false)
  local hunks = M.compute_hunks(entry.base_lines, cur_lines)
  return {
    side = side,
    src_buf = src_buf,
    work_win = work_win,
    lhs_win = lhs_win,
    repo_root = entry.repo_root,
    rel = entry.rel,
    base_lines = entry.base_lines,
    cur_lines = cur_lines,
    hunks = hunks,
  }
end

local function find_hunk_at_cursor(ctx, cur_win)
  local line1 = vim.api.nvim_win_get_cursor(cur_win)[1]
  local hunks = ctx.hunks or {}
  local is_lhs = (ctx.side == "lhs")

  for idx, h in ipairs(hunks) do
    local s = is_lhs and h[1] or h[3]
    local c = is_lhs and h[2] or h[4]
    if c > 0 then
      if line1 >= s and line1 <= s + c - 1 then
        return h, idx
      end
    else
      if line1 == math.max(1, s) then
        return h, idx
      end
    end
  end
  -- Fallback for pure deletions when cursor rests on the line immediately below the anchor
  for idx, h in ipairs(hunks) do
    local s = is_lhs and h[1] or h[3]
    local c = is_lhs and h[2] or h[4]
    if c == 0 and line1 == s + 1 then
      return h, idx
    end
  end
  return nil, nil
end

--- Open a base-vs-working plaintext diff for an .ipynb buffer in `origin_win`.
--- Returns false if `origin_win` is not displaying a pyo .ipynb buffer.
function M.open_diff(origin_win)
  origin_win = (origin_win and vim.api.nvim_win_is_valid(origin_win))
    and origin_win
    or vim.api.nvim_get_current_win()
  local cur_buf = vim.api.nvim_win_get_buf(origin_win)

  local st, pbuf_mod = get_ipynb_state(cur_buf)
  if not st then
    return false
  end

  if cur_buf == st.preview_buf and pbuf_mod then
    vim.api.nvim_win_call(origin_win, function()
      pbuf_mod.toggle_view(cur_buf)
    end)
  end

  local entry, err = refresh_base(st.bufnr)
  if not entry then
    vim.notify("pyo diff: " .. tostring(err), vim.log.levels.INFO)
    return true
  end

  M.update_signs(st.bufnr, false)

  local lhs_name = "pyo-diff://HEAD/" .. entry.rel
  if vim.wo[origin_win].diff then
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if w ~= origin_win and vim.wo[w].diff and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w)) == lhs_name then
        vim.api.nvim_set_current_win(w)
        return true
      end
    end
  end

  wipe_named_buf(lhs_name)

  vim.api.nvim_set_current_win(origin_win)
  local prev_sr = vim.o.splitright
  vim.o.splitright = false
  vim.cmd("leftabove vnew")
  vim.o.splitright = prev_sr

  local lhs_win = vim.api.nvim_get_current_win()
  local lhs_buf = vim.api.nvim_win_get_buf(lhs_win)
  vim.bo[lhs_buf].buftype = "nofile"
  vim.bo[lhs_buf].bufhidden = "wipe"
  vim.bo[lhs_buf].buflisted = false
  vim.bo[lhs_buf].swapfile = false
  vim.bo[lhs_buf].modifiable = true
  vim.api.nvim_buf_set_lines(lhs_buf, 0, -1, false, entry.base_lines)
  vim.bo[lhs_buf].modifiable = false
  vim.bo[lhs_buf].readonly = true
  vim.bo[lhs_buf].modified = false
  vim.bo[lhs_buf].filetype = "python"
  pcall(vim.api.nvim_buf_set_name, lhs_buf, lhs_name)

  local ok_ren, render_mod = pcall(require, "pyo.render")
  if ok_ren and render_mod.highlight_plaintext then
    render_mod.highlight_plaintext(lhs_buf)
  end

  vim.cmd("diffthis")
  if vim.api.nvim_win_is_valid(origin_win) then
    vim.api.nvim_win_call(origin_win, function()
      vim.cmd("diffthis")
    end)
  end

  local pair_aug = vim.api.nvim_create_augroup("PyoIpynbDiffPair_" .. lhs_buf, { clear = true })
  local closing_pair = false

  local function diffoff_origin()
    if vim.api.nvim_win_is_valid(origin_win) and vim.wo[origin_win].diff then
      vim.api.nvim_win_call(origin_win, function()
        vim.cmd("diffoff")
      end)
    end
  end

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = pair_aug,
    buffer = lhs_buf,
    once = true,
    callback = function()
      closing_pair = true
      pcall(vim.api.nvim_del_augroup_by_name, "PyoIpynbDiffPair_" .. lhs_buf)
      diffoff_origin()
    end,
  })

  vim.api.nvim_create_autocmd("QuitPre", {
    group = pair_aug,
    buffer = st.bufnr,
    callback = function()
      if closing_pair or vim.api.nvim_get_current_win() ~= origin_win then
        return
      end
      if vim.api.nvim_win_is_valid(lhs_win) and vim.api.nvim_win_get_buf(lhs_win) == lhs_buf then
        closing_pair = true
        pcall(vim.api.nvim_win_close, lhs_win, true)
      end
      diffoff_origin()
    end,
  })

  vim.api.nvim_create_autocmd("WinClosed", {
    group = pair_aug,
    pattern = tostring(origin_win),
    once = true,
    callback = function()
      if closing_pair then
        return
      end
      closing_pair = true
      pcall(vim.api.nvim_del_augroup_by_name, "PyoIpynbDiffPair_" .. lhs_buf)
      if vim.api.nvim_win_is_valid(lhs_win) and vim.api.nvim_win_get_buf(lhs_win) == lhs_buf then
        if #vim.api.nvim_tabpage_list_wins(0) > 1 then
          pcall(vim.api.nvim_win_close, lhs_win, true)
        else
          vim.api.nvim_win_call(lhs_win, function()
            pcall(vim.cmd, "diffoff")
            pcall(vim.cmd, "enew")
          end)
        end
      end
    end,
  })

  return true
end

--- Reset the hunk under the cursor in an .ipynb buffer (either LHS diff pane or RHS).
--- Returns false if the current buffer is not an .ipynb diff/buffer.
function M.reset_hunk(win)
  win = (win and vim.api.nvim_win_is_valid(win)) and win or vim.api.nvim_get_current_win()
  local ctx = M.resolve_context(win, true)
  if not ctx then
    return false
  end
  if ctx.error then
    vim.notify("pyo diff: " .. tostring(ctx.error), vim.log.levels.INFO)
    return true
  end

  local h = find_hunk_at_cursor(ctx, win)
  if not h then
    vim.notify("pyo diff: no hunk at cursor", vim.log.levels.INFO)
    return true
  end

  local start_b, count_b, start_c, count_c = h[1], h[2], h[3], h[4]
  local repl = {}
  for idx = start_b, start_b + count_b - 1 do
    table.insert(repl, ctx.base_lines[idx] or "")
  end

  if count_c == 0 then
    vim.api.nvim_buf_set_lines(ctx.src_buf, start_c, start_c, false, repl)
  else
    vim.api.nvim_buf_set_lines(ctx.src_buf, start_c - 1, start_c - 1 + count_c, false, repl)
  end

  local st, pbuf_mod = get_ipynb_state(ctx.src_buf)
  if st and pbuf_mod then
    local after_lines = vim.api.nvim_buf_get_lines(ctx.src_buf, 0, -1, false)
    local remaining = M.compute_hunks(ctx.base_lines, after_lines)
    local entry = cache[ctx.src_buf]
    if #remaining == 0 and entry and type(entry.base_raw_json) == "string" then
      local nb_mod = require("pyo.notebook")
      local base_nb = nb_mod.parse_ipynb(entry.base_raw_json)
      if base_nb then
        st.nb = base_nb
      end
      pbuf_mod.sync_from_plaintext(ctx.src_buf)
      entry.reverted_to_base = true
      entry.reverted_snapshot = nb_mod.serialize_ipynb(st.nb)
    else
      if entry then
        entry.reverted_to_base = false
        entry.reverted_snapshot = nil
      end
      pbuf_mod.sync_from_plaintext(ctx.src_buf)
    end

    local ok_ren, render_mod = pcall(require, "pyo.render")
    if ok_ren then
      render_mod.render_plaintext_stubs(ctx.src_buf, st)
    end
    local ok_lsp, lsp_mod = pcall(require, "pyo.lsp")
    if ok_lsp then
      lsp_mod.sync(ctx.src_buf, false)
    end
  end

  M.update_signs(ctx.src_buf, false)
  if vim.wo[win].diff then
    pcall(vim.cmd, "diffupdate")
  end
  return true
end

--- Navigate to next/prev hunk in an .ipynb buffer (works both standalone and in diff mode).
function M.nav_hunk(direction, win)
  win = (win and vim.api.nvim_win_is_valid(win)) and win or vim.api.nvim_get_current_win()
  local ctx = M.resolve_context(win, false)
  if not ctx then
    return false
  end

  if vim.wo[win].diff then
    pcall(vim.cmd, "normal! " .. (direction == "next" and "]c" or "[c"))
    return true
  end

  local hunks = ctx.hunks or {}
  if #hunks == 0 then
    return true
  end

  local cur_line = vim.api.nvim_win_get_cursor(win)[1]
  local chosen = nil
  if direction == "next" then
    for _, h in ipairs(hunks) do
      local target = math.max(1, h[3])
      if target > cur_line then
        chosen = target
        break
      end
    end
    chosen = chosen or math.max(1, hunks[1][3])
  else
    for i = #hunks, 1, -1 do
      local target = math.max(1, hunks[i][3])
      if target < cur_line then
        chosen = target
        break
      end
    end
    chosen = chosen or math.max(1, hunks[#hunks][3])
  end

  local max_l = math.max(1, vim.api.nvim_buf_line_count(ctx.src_buf))
  vim.api.nvim_win_set_cursor(win, { math.min(chosen, max_l), 0 })
  return true
end

--- Preview the hunk under the cursor in a floating window (<leader>gp).
function M.preview_hunk(win)
  win = (win and vim.api.nvim_win_is_valid(win)) and win or vim.api.nvim_get_current_win()
  local ctx = M.resolve_context(win, false)
  if not ctx then
    return false
  end
  if ctx.error then
    vim.notify("pyo diff: " .. tostring(ctx.error), vim.log.levels.INFO)
    return true
  end

  local h = find_hunk_at_cursor(ctx, win)
  if not h then
    vim.notify("pyo diff: no hunk at cursor", vim.log.levels.INFO)
    return true
  end

  local start_b, count_b, start_c, count_c = h[1], h[2], h[3], h[4]
  local preview = {
    string.format("@@ -%d,%d +%d,%d @@", start_b, count_b, start_c, count_c),
  }
  for idx = start_b, start_b + count_b - 1 do
    table.insert(preview, "-" .. (ctx.base_lines[idx] or ""))
  end
  for idx = start_c, start_c + count_c - 1 do
    table.insert(preview, "+" .. (ctx.cur_lines[idx] or ""))
  end

  vim.lsp.util.open_floating_preview(preview, "diff", {
    border = "rounded",
    focusable = false,
  })
  return true
end

return M
