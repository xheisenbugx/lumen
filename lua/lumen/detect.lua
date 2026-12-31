local M = {}
local scan = require("lumen.detect.scan")
M.manager = scan.manager

local function context(buf)
  local path = vim.api.nvim_buf_get_name(buf)
  local dir = path ~= "" and vim.bo[buf].buftype == "" and vim.fs.dirname(path) or vim.uv.cwd()
  return dir, Lumen.root(buf), vim.fs.root(dir, ".git") or ""
end

local function enrich(info, buf)
  local project = require("lumen.project")
  info.trusted = project.trusted and project.root() == info.workspace_root
  local attached = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    attached[client.name] = true
  end
  info.conflicts = {}
  for _, pair in ipairs({
    { "vtsls", "ts_ls" },
    { "vtsls", "denols" },
    { "pyright", "basedpyright" },
    {
      "pylsp",
      "basedpyright",
    },
  }) do
    if attached[pair[1]] and attached[pair[2]] then
      table.insert(info.conflicts, table.concat(pair, " + "))
    end
  end
  return info
end

function M.project(buf)
  buf = buf or 0
  return enrich(scan.scan(context(buf)), buf)
end

-- The worker has no editor API. Pass only plain paths and return plain data.
local source = debug.getinfo(scan.scan, "S").source:sub(2)
function M.async(buf, callback)
  local path = vim.api.nvim_buf_get_name(buf)
  local work = vim.uv.new_work(
    function(module, dir, root, git)
      local ok, data = pcall(function()
        return vim.mpack.encode(dofile(module).scan(dir, root, git))
      end)
      if ok then
        return data
      end
      return nil, tostring(data)
    end,
    vim.schedule_wrap(function(data, err)
      if not vim.api.nvim_buf_is_loaded(buf) or vim.api.nvim_buf_get_name(buf) ~= path then
        return
      end
      if not data then
        return Lumen.warn("Project scan failed: " .. tostring(err))
      end
      callback(enrich(vim.mpack.decode(data), buf))
    end)
  )
  work:queue(source, context(buf))
end

local function missing(info)
  local packs = require("lumen.packs")
  local enabled, dismissed = packs.enabled(), packs.state().dismissed
  return vim.tbl_filter(function(name)
    return not enabled[name] and not vim.tbl_contains(dismissed, name) and packs.exists(name)
  end, info.packs)
end

function M.preview(info, names)
  local packs = require("lumen.packs")
  local lines = { info.workspace_root }
  if info.package_manager then
    lines[#lines + 1] = "Scripts use " .. info.package_manager
  end
  if info.venv then
    lines[#lines + 1] = "Python environment " .. info.venv
  end
  if #info.toolchain > 0 then
    lines[#lines + 1] = table.concat(info.toolchain, ", ")
  end
  for _, conflict in ipairs(info.conflicts or {}) do
    lines[#lines + 1] = "Overlapping language servers · " .. conflict .. " · :Lumen why lsp"
  end
  for name, exe in pairs(info.local_tools or {}) do
    lines[#lines + 1] = "Local " .. name .. " · " .. exe
  end
  if info.tools.biome and info.tools.prettier then
    lines[#lines + 1] = "Both Biome and Prettier detected. Check :Lumen why format"
  end
  local visited = {}
  local function describe(name, reason)
    if visited[name] then
      return
    end
    visited[name] = true
    local p = packs.get(name) or {}
    local tools = vim.list_extend(vim.tbl_keys(p.servers or {}), p.tools or {})
    table.sort(tools)
    lines[#lines + 1] = ("+ %s (%s)%s"):format(name, reason, p.plugins and " · restart" or "")
    for label, list in pairs({
      Tools = tools,
      Parsers = p.parsers or {},
      Requires = packs.missing(p),
      Plugins = vim.tbl_map(function(spec)
        return type(spec) == "string" and spec or spec[1]
      end, p.plugins or {}),
    }) do
      if #list > 0 then
        lines[#lines + 1] = "  " .. label .. "  " .. table.concat(list, ", ")
      end
    end
    for _, dep in ipairs(p.extends or {}) do
      describe(dep, "needed by " .. name)
    end
  end
  for _, name in ipairs(names) do
    describe(name, info.reasons[name])
  end
  return lines
end

local function preview(info)
  local names = missing(info)
  local packs = require("lumen.packs")
  local lines = M.preview(info, names)
  if #names == 0 then
    lines[#lines + 1] = "No additional packs recommended. Browse with :Lumen packs"
    return Lumen.notify(table.concat(lines, "\n"))
  end
  local cwd = vim.uv.fs_realpath(vim.uv.cwd())
  local root = info.workspace_root
  local choices = { "Enable globally", "Customize in pack picker", "Dismiss" }
  if cwd == root or vim.startswith(cwd, root .. "/") then
    table.insert(choices, 1, "Enable for this project")
  else
    lines[#lines + 1] = "Start Neovim inside this workspace for project-only setup."
  end
  local function choose(choice)
    if choice == "Customize in pack picker" then
      return packs.pick()
    end
    if not choice or choice == "Dismiss" then
      return
    end
    packs.enable_many(names, choice == "Enable for this project" and root or nil)
  end
  -- Keep the complete installation plan readable on small terminals.
  local buf = vim.api.nvim_create_buf(false, true)
  vim.cmd("botright split")
  vim.api.nvim_win_set_buf(0, buf)
  local win = vim.api.nvim_get_current_win()
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  table.insert(lines, 1, "Project setup   ·   Enter to choose scope   ·   q to cancel")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf })
  vim.keymap.set("n", "<CR>", function()
    vim.api.nvim_win_close(win, false)
    vim.ui.select(choices, { prompt = "Enable " .. table.concat(names, ", ") .. "?" }, choose)
  end, { buffer = buf })
end

function M.setup()
  local buf = vim.api.nvim_get_current_buf()
  M.async(buf, function(info)
    if vim.api.nvim_get_current_buf() == buf then
      preview(info)
    end
  end)
end

function M.hint(buf)
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" or #vim.api.nvim_list_uis() == 0 then
    return
  end
  M.async(buf, function(info)
    if buf ~= vim.api.nvim_get_current_buf() then
      return
    end
    local names = missing(info)
    if #names > 0 then
      Lumen.notify(
        "Detected " .. table.concat(names, ", ") .. " · preview setup with :Lumen setup",
        nil,
        { id = "lumen.pack_suggest", timeout = 10000 }
      )
    end
  end)
end
return M
