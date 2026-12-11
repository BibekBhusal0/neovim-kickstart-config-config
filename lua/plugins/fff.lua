local wrap_keys = require "utils.wrap_keys"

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

local findInLazy = ":FFF " .. vim.fs.joinpath(vim.fn.stdpath "data", "lazy") .. "<CR>"
local findInConfig = ":FFF " .. vim.fn.stdpath "config" .. "<CR>"
local grep_under_cursor = ':lua require("fff").live_grep_under_cursor()<Cr>'

local findInCurrentBufferDir = function()
  local current_file = vim.api.nvim_buf_get_name(0)
  if current_file == "" then
    require("fff").find_files { cwd = vim.fn.getcwd() }
  else
    require("fff").find_files { cwd = vim.fn.fnamemodify(current_file, ":h") }
  end
end

return {
  "dmtrKovalenko/fff.nvim",
  dependencies = { { "folke/snacks.nvim", lazy = true } },
  build = function()
    require("fff.download").download_or_build_binary()
  end,

  opts = {
    prompt = "> ",
    prompt_vim_mode = true,
    keymaps = { move_up = { "<C-k>" }, move_down = { "<C-j>" } },
    git = { status_text_color = true },
    debug = { enabled = false, show_scores = false },
  },
  config = function(_, opts)
    require("fff").setup(opts)

    local ok_ui, picker_ui = pcall(require, "fff.picker_ui.picker_ui")
    local ok_state, picker_state = pcall(require, "fff.picker_ui.picker_ui_state")
    if not ok_ui or not ok_state then
      return
    end

    local orig_select = picker_ui.select
    picker_ui.select = function(action)
      local paths = {}
      if action == nil or action == "edit" then
        local ok, entries = pcall(picker_state.get_selected_file_entries)
        if ok and entries then
          for _, entry in ipairs(entries) do
            table.insert(paths, entry.edit_path)
          end
        end
      end

      orig_select(action)

      if #paths > 0 then
        vim.schedule(function()
          for _, path in ipairs(paths) do
            local bufnr = vim.fn.bufnr(path)
            if bufnr ~= -1 and not vim.api.nvim_buf_is_loaded(bufnr) then
              pcall(vim.fn.bufload, bufnr)
            end
          end
        end)
      end
    end
  end,
  keys = wrap_keys {
    { "<Leader>ff", ":FFF<CR>", desc = "Find files" },
    { "<Leader>fw", ":Grep<CR>", desc = "Live grep" },
    { "<Leader>fG", ":Grep mode=fuzzy<CR>", desc = "Live grep (fuzzy)" },
    { "<Leader>fW", grep_under_cursor, desc = "Find current word" },
    { "<Leader>fj", findInCurrentBufferDir, desc = "Find files in current buffer directory" },
    { "<Leader>fC", findInConfig, desc = "Find Files in config directory" },
    { "<Leader>fL", findInLazy, desc = "Find Files in Lazy directory" },
  },
}
