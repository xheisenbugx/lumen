local M = {}
local api = vim.api
local state = require("lumen.state")
local path = vim.fn.stdpath("state") .. "/lumen/actions.json"

function M.list(commands)
  local items, seen = {}, {}
  local usage = state.read(path)
  local function add(name, tag, run, priority)
    local label = name .. "   ·   " .. tag
    items[#items + 1] = { text = label, run = run, score = (priority or 0) + (tonumber(usage[label]) or 0) }
  end
  for name, action in pairs(commands) do
    if name ~= "actions" then
      add(action.desc, ":Lumen " .. name, function()
        action.run({})
      end, 3)
    end
  end
  local settings = require("lumen.settings")
  for _, field in ipairs(settings.schema) do
    local key = field[1]
    add("Change " .. field[3], key, function()
      settings.open(key)
    end, 1)
  end
  for _, cmd in ipairs({
    "tasks cancel",
    "tasks history",
    "workspace worktrees",
    "workspace switch",
    "workspace pins",
    "workspace searches",
    "update preview",
    "why format",
    "why diagnostics",
    "why slow",
  }) do
    add(cmd, ":Lumen " .. cmd, function()
      vim.cmd("Lumen " .. cmd)
    end, 2)
  end
  for _, maps in ipairs({ api.nvim_buf_get_keymap(0, "n"), api.nvim_get_keymap("n") }) do
    for _, m in ipairs(maps) do
      local lhs = m.lhsraw or vim.keycode(m.lhs)
      if
        not seen[lhs]
        and m.desc
        and not m.lhs:find("^<Plug>")
        and not m.lhs:find("^<SNR>")
        and m.desc ~= "Action palette"
      then
        add(m.desc, vim.fn.keytrans(lhs), function()
          api.nvim_feedkeys(lhs, "m", false)
        end, m.buffer ~= 0 and 5 or 0)
      end
      seen[lhs] = true
    end
  end
  for name, spec in pairs(api.nvim_get_commands({ builtin = false })) do
    if spec.nargs == "0" and name ~= "Lumen" then
      add(spec.desc or name, ":" .. name, function()
        vim.cmd({ cmd = name })
      end)
    end
  end
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/codeAction" }) > 0 then
    add("Code actions at cursor", "LSP", vim.lsp.buf.code_action, 6)
  end
  for _, task in ipairs(require("lumen.tasks").discover(nil, true)) do
    add("Run " .. task.name, task.source, function()
      require("lumen.tasks").run_terminal(task)
    end, 2)
  end
  table.sort(items, function(a, b)
    if a.score ~= b.score then
      return a.score > b.score
    end
    return a.text < b.text
  end)
  return items
end

function M.pick(commands)
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  vim.ui.select(M.list(commands), {
    prompt = "Actions",
    format_item = function(item)
      return item.text
    end,
  }, function(item)
    if not item then
      return
    end
    vim.schedule(function()
      if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
        return Lumen.warn("The original buffer changed")
      end
      api.nvim_set_current_win(win)
      state.change(path, function(data)
        data[item.text] = (tonumber(data[item.text]) or 0) + 1
      end)
      local ok, err = pcall(item.run)
      if not ok then
        Lumen.error(err)
      end
    end)
  end)
end

return M
