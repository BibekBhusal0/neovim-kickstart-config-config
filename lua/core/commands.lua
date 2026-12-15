local map = require "utils.map"
local sc_utils = require "utils.screenshot"

function RemoveAllComments(o)
  local bufnr = 0
  local parser = vim.treesitter.get_parser(bufnr)
  if not parser then
    return
  end
  local tree = parser:parse()[1]
  local root = tree:root()

  -- reuse the language's own textobject query for @comment.outer so node
  -- names stay correct per-language (rust: line_comment/block_comment,
  -- c: comment, ...). falls back to a minimal query if none is installed.
  local ok, query = pcall(vim.treesitter.query.get, parser:lang(), "textobjects")
  local has_comment_capture = ok and query and vim.tbl_contains(query.captures, "comment.outer")
  if not has_comment_capture then
    local ok_fallback, fallback =
      pcall(vim.treesitter.query.parse, parser:lang(), "(comment) @comment.outer")
    if not ok_fallback then
      vim.notify("RemoveComments: no comment query for " .. parser:lang(), vim.log.levels.WARN)
      return
    end
    query = fallback
  end

  local comments = {}
  local range
  if o.range and o.range > 0 and o.line1 and o.line2 then
    range = { start_line = o.line1, end_line = o.line2 }
  else
    range = { start_line = 1, end_line = vim.fn.line "$" }
  end
  local start_row = range.start_line - 1
  local end_row = range.end_line - 1

  local seen = {}
  for id, node in query:iter_captures(root, bufnr) do
    -- the textobjects query also captures functions/classes/etc, so only
    -- keep @comment.outer nodes (and dedupe when both .inner/.outer hit)
    if query.captures[id] == "comment.outer" then
      local node_start_row, node_start_col, node_end_row, node_end_col = node:range()
      local key = table.concat({ node_start_row, node_start_col, node_end_row, node_end_col }, ":")
      if not seen[key] and node_start_row >= start_row and node_end_row <= end_row then
        seen[key] = true
        table.insert(comments, { node_start_row, node_start_col, node_end_row, node_end_col })
      end
    end
  end

  table.sort(comments, function(a, b)
    if a[1] == b[1] then
      return a[2] > b[2]
    end
    return a[1] > b[1]
  end)

  for _, r in ipairs(comments) do
    local range_start_row, range_start_col, range_end_row, range_end_col = r[1], r[2], r[3], r[4]

    local lines = vim.api.nvim_buf_get_lines(bufnr, range_start_row, range_end_row + 1, false)
    if #lines > 0 then
      local first_line = lines[1]
      local last_line = lines[#lines]

      local before = first_line:sub(1, range_start_col):gsub("%s*$", "")
      local after = last_line:sub(range_end_col + 1):gsub("^%s*", "")

      if before == "" and after == "" then
        vim.api.nvim_buf_set_lines(bufnr, range_start_row, range_end_row + 1, false, {})
      else
        vim.api.nvim_buf_set_text(
          bufnr,
          range_start_row,
          0,
          range_end_row,
          #last_line,
          { before .. after }
        )
      end
    end
  end
end

local function parse(args)
  if type(args) == "string" then
    args = vim.split(args, " ")
  end
  local result = {}
  for _, arg in ipairs(args) do
    local i = arg:find("=", 1, true)
    if not i then
      result[arg] = true
    else
      local key = arg:sub(1, i - 1)
      local value = arg:sub(i + 1)
      result[key] = value
    end
  end
  return result
end

vim.api.nvim_create_user_command("S", function(o)
  local opts = parse(o.fargs)
  local type = "image"
  local range
  if o.range and o.range > 0 and o.line1 and o.line2 then
    range = { start_line = o.line1, end_line = o.line2 }
  else
    range = { start_line = 1, end_line = vim.fn.line "$" }
  end
  local snapConfig = { additional_template_data = { theme = opts.theme or "crimson" } }

  if opts.html then
    type = "html"
  end
  if opts.clip then
    snapConfig.copy_to_clipboard = { [type] = true }
  else
    snapConfig.copy_to_clipboard = { [type] = false }
  end
  if opts.disk == false then
    snapConfig.save_to_disk = { [type] = false }
  else
    if opts.disk == true then
      snapConfig.save_to_disk = { [type] = true }
    else
      snapConfig.save_to_disk = { [type] = not snapConfig.copy_to_clipboard[type] }
    end
  end
  if opts.hide_line_numbers ~= true then
    snapConfig.additional_template_data.line_number = {
      start = range.start_line - 1,
      width = #tostring(range.end_line - 1),
      show = true,
    }
  end
  if opts.hide_tabs ~= true then
    snapConfig.additional_template_data.file_name = sc_utils.get_file_name()
  end
  if opts.hide_git ~= true then
    snapConfig.additional_template_data.git = sc_utils.get_repo()
  end

  require("snap.config").set(snapConfig)
  local Runner = require "snap.runner"
  Runner.run { range = range, type = type }

  -- Reset template after 2 sec
  vim.defer_fn(function()
    require("snap.config").set { additional_template_data = sc_utils.defaultTemplate }
  end, 2000)
end, {
  nargs = "*",
  range = true,
  complete = "custom,v:lua.require'completion.screenshot'.complete_args",
})

-- FFF
vim.api.nvim_create_user_command("FFF", function(o)
  local cwd = nil
  if o.args ~= "" then
    cwd = o.args
  end
  require("fff").find_files { cwd = cwd }
end, { nargs = "*", complete = "dir" })

local grep_modes = { "plain", "regex", "fuzzy", "definition_only" }

local function complete_grep(arglead)
  local key, value = arglead:match "^([^=]+)=(.*)$"
  if key == "cwd" then
    return vim.tbl_map(function(path)
      return "cwd=" .. path
    end, vim.fn.getcompletion(value, "dir"))
  end
  if key ~= "mode" then
    return {}
  end
  return vim.tbl_map(
    function(mode)
      return "mode=" .. mode
    end,
    vim.tbl_filter(function(mode)
      return mode:sub(1, #value) == value
    end, grep_modes)
  )
end

-- :Grep [mode=<mode>] [cwd=<dir>] [query...]
-- Bare words form the query. mode= picks the starting mode; the other
-- modes stay in the <S-Tab> cycle behind it.
vim.api.nvim_create_user_command("Grep", function(o)
  local mode, cwd, query = nil, nil, {}
  for _, arg in ipairs(o.fargs) do
    local key, value = arg:match "^([^=]+)=(.*)$"
    if key == "mode" then
      mode = value
    elseif key == "cwd" then
      cwd = value ~= "" and vim.fn.expand(value) or nil
    else
      table.insert(query, arg)
    end
  end

  local modes = nil
  if mode then
    if not vim.tbl_contains(grep_modes, mode) then
      -- WARN, not ERROR: an ERROR-level notify inside a user command becomes a hard exception
      vim.notify(
        ("Invalid grep mode %q (expected one of: %s)"):format(mode, table.concat(grep_modes, ", ")),
        vim.log.levels.WARN
      )
      return
    end
    modes = { mode }
    for _, m in ipairs(grep_modes) do
      if m ~= mode then
        table.insert(modes, m)
      end
    end
  end

  require("fff").live_grep {
    cwd = cwd,
    query = #query > 0 and table.concat(query, " ") or nil,
    grep = modes and { modes = modes } or nil,
  }
end, { nargs = "*", complete = complete_grep })

-- toggle boolean
local function toggle_bool()
  local word = vim.fn.expand "<cword>"
  local pairs = {
    { "true", "false" },
    { "True", "False" },
    { "TRUE", "FALSE" },
    { "yes", "no" },
    { "public", "private" },
    { "usize", "isize" },
    { "on", "off" },
    { "0", "1" },
  }

  for _, pair in ipairs(pairs) do
    if word == pair[1] then
      return vim.cmd("normal! ciw" .. pair[2])
    end
    if word == pair[2] then
      return vim.cmd("normal! ciw" .. pair[1])
    end
  end

  print "Not a boolean!"
end

vim.api.nvim_create_user_command("RemoveComments", RemoveAllComments, { range = true })
vim.api.nvim_create_user_command("ToggleBool", toggle_bool, {})

map("gt", ":ToggleBool<Cr>", "Toogle Boolean")
map("<leader>rc", ":RemoveComments<Cr>", "Remove comments", { "n", "x" })
map("<leader>sc", ":S clip<Cr>", "Screenshot to clipboard", { "n", "x" })
map("<leader>sC", ":S<Cr>", "Screenshot to disk", { "n", "x" })
