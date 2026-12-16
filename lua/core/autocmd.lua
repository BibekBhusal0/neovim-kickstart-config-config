-- Highlight on yank
local map = require "utils.map"
local highlight_group = vim.api.nvim_create_augroup("YankHighlight", { clear = true })
vim.api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    vim.highlight.on_yank()
  end,
  group = highlight_group,
  pattern = "*",
})

-- Restore cursor to file position in previous editing session
vim.api.nvim_create_autocmd("BufReadPost", {
  callback = function(args)
    local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
    local line_count = vim.api.nvim_buf_line_count(args.buf)
    if mark[1] > 0 and mark[1] <= line_count then
      vim.api.nvim_win_set_cursor(0, mark)
      -- defer centering slightly so it's applied after render
      vim.schedule(function()
        vim.cmd "normal! zz"
      end)
    end
  end,
})

-- Fall back to # comments when filetype has no commentstring
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "FileType", "BufEnter" }, {
  callback = function(args)
    if vim.bo[args.buf].commentstring == "" then
      vim.bo[args.buf].commentstring = "# %s"
    end
  end,
})

-- auto resize splits when the terminal's window is resized
vim.api.nvim_create_autocmd("VimResized", {
  command = "wincmd =",
})

vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("FileTypeConfig", { clear = true }),
  callback = function(args)
    if args.file:match "%.md$" then
      vim.opt_local.wrap = true
    end

    -- Force 2-space indentation
    vim.opt_local.expandtab = true
    vim.opt_local.tabstop = 2
    vim.opt_local.softtabstop = 2
    vim.opt_local.shiftwidth = 2

    -- Pressing enter in commnet don't make another line comment
    vim.opt_local.formatoptions:remove { "c", "r", "o" }
    -- Opening help in v split
    if args.filetype == "help" then
      vim.cmd "wincmd L"
      -- Hiding scrollbar
    elseif vim.tbl_contains({ "telescope", "mason", "lazy" }, args.filetype) then
      vim.opt_local.spell = false
    end

    if args.match == "markdown" then
      map("<Tab>", "<C-t>", "Indent line", "i", { buffer = args.buf })
      map("<S-Tab>", "<C-d>", "Unindent line", "i", { buffer = args.buf })
      local md = require "utils.markdown"
      map("<leader>cc", md.copy_codeblock, "Copy codeblock", "n", { buffer = args.buf })
      map("]c", md.next_codeblock, "Next codeblock", "n", { buffer = args.buf })
      map("[c", md.prev_codeblock, "Previous codeblock", "n", { buffer = args.buf })
    end
  end,
})

-- Lsp progress
vim.api.nvim_create_autocmd("LspProgress", {
  callback = function(ev)
    if vim.fn.mode() == "c" then
      return
    end
    local value = ev.data.params.value
    if value.kind == "end" then
      return
    end
    vim.api.nvim_echo({ { value.message or "done" } }, false, {
      id = "lsp." .. ev.data.client_id,
      kind = "progress",
      source = "vim.lsp",
      title = value.title,
      status = value.kind ~= "end" and "running" or "success",
      percent = value.percentage,
    })
  end,
})
