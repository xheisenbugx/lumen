local M = { locations = {} }
local path = vim.fn.stdpath("state") .. "/lumen/history.json"
local state = require("lumen.state")

function M.record(root, task, secs, code, cancelled)
  state.change(path, function(data)
    local history = type(data[root]) == "table" and data[root] or {}
    table.insert(history, 1, { name = task.name, elapsed = secs, code = code, cancelled = cancelled, at = os.time() })
    data[root] = vim.list_slice(history, 1, 30)
  end)
end

function M.pick()
  local history = state.read(path)[Lumen.root()]
  if type(history) ~= "table" or #history == 0 then
    return Lumen.notify("No background task history here")
  end
  local lines = {}
  for _, run in ipairs(history) do
    if type(run) == "table" and type(run.elapsed) == "number" and type(run.at) == "number" then
      lines[#lines + 1] = ("%s  %6.2fs  %-10s  %s"):format(
        os.date("%m-%d %H:%M", run.at),
        run.elapsed,
        run.cancelled and "cancelled" or "exit " .. tostring(run.code),
        tostring(run.name)
      )
    end
  end
  vim.ui.select(lines, { prompt = "Recent background runs" }, function() end)
end

function M.problems()
  local root = Lumen.root()
  local items = {}
  for _, d in ipairs(vim.diagnostic.toqflist(vim.diagnostic.get(nil))) do
    if d.bufnr and vim.api.nvim_buf_is_valid(d.bufnr) and Lumen.root(d.bufnr) == root then
      items[#items + 1] = d
    end
  end
  for _, item in ipairs(M.locations[root] or {}) do
    if item.valid == 1 then
      items[#items + 1] = item
    end
  end
  vim.fn.setqflist({}, " ", { title = "Problems · " .. root, items = items })
  if #items > 0 then
    vim.cmd("botright copen")
  else
    Lumen.notify("No problems in " .. root)
  end
end
return M
