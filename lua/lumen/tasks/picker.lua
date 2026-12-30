return function(M)
  local tasks = M.discover()
  if #tasks == 0 then
    return Lumen.warn("No tasks found for this project — add your own with `tasks = {}` in lua/config/lumen.lua")
  end
  local last = M.last()
  local root = Lumen.root()
  local items = {}
  for _, t in ipairs(tasks) do
    local is_last = last and last.cmd == t.cmd and last.cwd == t.cwd
    local where = t.cwd == root and "" or ("  " .. vim.fn.fnamemodify(t.cwd, ":."))
    items[#items + 1] = {
      text = t.name .. " " .. t.cmd .. " " .. t.source,
      task = t,
      last = is_last,
      score_add = is_last and 1000 or 0,
      preview = { text = ("# %s  (%s)\ncd %s\n%s\n"):format(t.name, t.source, t.cwd, t.cmd), ft = "sh" },
      where = where,
    }
  end
  if not _G.Snacks then
    -- snacks.nvim disabled: the plain vim.ui.select list
    return vim.ui.select(items, {
      prompt = "Run task",
      format_item = function(item)
        return ("%s%-26s %-15s %s%s"):format(
          item.last and "↻ " or "  ",
          item.task.name,
          item.task.source,
          item.task.cmd,
          item.where
        )
      end,
    }, function(item)
      if item then
        M.run_terminal(item.task)
      end
    end)
  end
  Snacks.picker({
    title = "Tasks",
    items = items,
    preview = "preview",
    layout = { preset = "select", layout = { width = 0.6 } },
    format = function(item)
      return {
        { item.last and "↻ " or "  ", "LumenStlModified" },
        { ("%-26s"):format(item.task.name), "SnacksPickerFile" },
        { ("%-15s"):format(item.task.source), "SnacksPickerDir" },
        { item.task.cmd, "Comment" },
        { item.where, "SnacksPickerDir" },
      }
    end,
    win = {
      input = {
        keys = {
          ["<c-q>"] = { "task_background", mode = { "n", "i" }, desc = "Run in background → quickfix" },
          ["<c-e>"] = { "task_edit", mode = { "n", "i" }, desc = "Edit command, then run" },
        },
      },
    },
    actions = {
      task_background = function(picker, item)
        picker:close()
        if item then
          M.run_background(item.task)
        end
      end,
      task_edit = function(picker, item)
        picker:close()
        if not item then
          return
        end
        vim.ui.input({ prompt = "Run: ", default = item.task.cmd }, function(cmd)
          if cmd and cmd ~= "" then
            M.run_terminal(vim.tbl_extend("force", item.task, { cmd = cmd, name = cmd }))
          end
        end)
      end,
    },
    confirm = function(picker, item)
      picker:close()
      if item then
        M.run_terminal(item.task)
      end
    end,
  })
end
