local map = require "utils.map"

vim.api.nvim_create_user_command("Git", function(o)
  local args = vim.tbl_map(vim.fn.expandcmd, o.fargs)
  if #args == 0 then
    return
  end
  local cmd = "git " .. table.concat(args, " ")
  vim.notify(cmd, vim.log.levels.INFO)
  vim.system(vim.list_extend({ "git" }, args), { text = true }, function(result)
    vim.schedule(function()
      local output = vim.trim((result.stdout or "") .. (result.stderr or ""))
      if result.code == 0 then
        vim.notify(output ~= "" and output or (cmd .. " done"), vim.log.levels.INFO)
      else
        vim.notify(cmd .. " failed\n" .. output, vim.log.levels.ERROR)
      end
    end)
  end)
end, { nargs = "*" })

map("<leader>g/", ":Git stash<CR>", "Git stash")
map("<leader>g[", ":Git push --force<CR>", "Git push Force")
map("<leader>gA", ":Git add %<CR>", "Git add current file")
map("<leader>ga", ":Git add .<CR>", "Git add all files")
map("<leader>gi", ":Git init<CR>", "Git Init")
map("<leader>gJ", ":Git commit --amend --no-edit<CR>", "Git commit to last commit")
map("<leader>gj", ":Git commit -a --amend --no-edit<CR>", "Git add and commit to last commit")
map("<leader>gP", ":Git pull<CR>", "Git pull")
map("<leader>gp", ":Git push<CR>", "Git push")

return {
  require "plugins.git.diffview",
  require "plugins.git.gitsigns",
  require "plugins.git.octo",
  require "plugins.git.pipeline",
  require "plugins.git.utils",
  require "plugins.git.worktree",
}
