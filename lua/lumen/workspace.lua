-- Keep one session per directory and branch. A different checkout gets its own
-- editor process so project trust, servers, packs and unsaved buffers stay isolated.
local M = {}
local api = vim.api
local state = require("lumen.state")
local file = vim.fn.stdpath("state") .. "/lumen/workspaces.json"

local function current()
  local persistence = require("persistence")
  return persistence.current(), vim.fn.getcwd(), persistence.branch()
end

local function entry(id)
  local data = state.read(file)[id]
  return type(data) == "table" and data or {}
end

function M.save()
  local id, cwd, branch = current()
  local terminals, breakpoints = {}, {}
  for _, b in ipairs(api.nvim_list_bufs()) do
    local dir = vim.b[b].lumen_terminal_cwd
    if dir then
      terminals[#terminals + 1] = dir ~= "" and dir or cwd
    end
  end
  local dap = package.loaded["dap.breakpoints"]
  if dap then
    for buf, points in pairs(dap.get()) do
      local name = api.nvim_buf_get_name(buf)
      if name ~= "" then
        breakpoints[name] = {}
        for _, point in ipairs(points) do
          table.insert(breakpoints[name], point.line)
        end
      end
    end
  end
  state.change(file, function(data)
    local info = type(data[id]) == "table" and data[id] or {}
    info.dir, info.branch, info.time = cwd, branch, os.time()
    info.search = vim.fn.getreg("/")
    info.terminals = terminals
    if dap then
      info.breakpoints = breakpoints
    end
    info.diagnostics = require("lumen.diagnostics").mode
    info.format = vim.g.lumen_autoformat
    info.test = vim.g.lumen_last_test
    data[id] = info
  end)
end

local function restore()
  local info = entry(current())
  if type(info.search) == "string" then
    vim.fn.setreg("/", info.search)
  end
  if type(info.format) == "boolean" then
    vim.g.lumen_autoformat = info.format
  end
  local diagnostics = require("lumen.diagnostics")
  if vim.tbl_contains(diagnostics.modes, info.diagnostics) then
    diagnostics.mode = info.diagnostics
    diagnostics.setup()
  end
  if type(info.test) == "string" then
    vim.g.lumen_last_test = info.test
  end
  if type(info.breakpoints) == "table" and next(info.breakpoints) and Lumen.has("nvim-dap") then
    local dap = require("dap.breakpoints")
    for name, lines in pairs(info.breakpoints) do
      local b = type(name) == "string" and vim.fn.bufnr(name) or -1
      if b > 0 and api.nvim_buf_is_loaded(b) and type(lines) == "table" then
        for _, line in ipairs(lines) do
          if type(line) == "number" and line >= 1 and line <= api.nvim_buf_line_count(b) then
            dap.set({}, b, line)
          end
        end
      end
    end
  end
end

function M.setup()
  local group = api.nvim_create_augroup("lumen_workspace", { clear = true })
  api.nvim_create_autocmd("User", { group = group, pattern = "PersistenceSavePost", callback = M.save })
  api.nvim_create_autocmd("User", { group = group, pattern = "PersistenceLoadPost", callback = restore })
end

local function open(dir, expected)
  if vim.fn.isdirectory(dir) ~= 1 then
    return Lumen.warn("Missing workspace " .. dir)
  end
  if expected and expected ~= "" then
    local branch = vim.system({ "git", "-C", dir, "branch", "--show-current" }, { text = true }):wait(1500)
    if branch.code ~= 0 or vim.trim(branch.stdout or "") ~= expected then
      return Lumen.warn("This session belongs to " .. expected .. ". Switch branches first or open its worktree.")
    end
  end
  vim.cmd.tabnew()
  local buf = api.nvim_get_current_buf()
  local job = vim.fn.jobstart({ vim.v.progpath, "+Lumen workspace restore" }, {
    term = true,
    cwd = dir,
    on_exit = function(_, code)
      if code == 0 then
        vim.schedule(function()
          if api.nvim_buf_is_valid(buf) then
            api.nvim_buf_delete(buf, { force = true })
          end
        end)
      end
    end,
  })
  if job <= 0 then
    return Lumen.error("Could not open " .. dir)
  end
  vim.cmd.startinsert()
end

function M.worktrees(text)
  local items = {}
  for field in text:gmatch("[^%z]+") do
    local dir = field:match("^worktree (.+)")
    if dir then
      items[#items + 1] = { dir = dir }
    end
    local branch = field:match("^branch refs/heads/(.+)")
    if branch and #items > 0 then
      items[#items].branch = branch
    end
  end
  return items
end

local function select(items)
  if #items == 0 then
    return Lumen.notify("Save your first workspace with :Lumen workspace save")
  end
  vim.ui.select(items, {
    prompt = "Open in an isolated editor tab",
    format_item = function(item)
      return ("%s  %s  %s"):format(vim.fn.fnamemodify(item.dir, ":~"), item.branch or "", item.status or "")
    end,
  }, function(item)
    if item then
      vim.schedule(function()
        open(item.dir, item.branch)
      end)
    end
  end)
end

local function git(root, args, done)
  if vim.fn.executable("git") == 0 then
    return Lumen.warn("Git is required")
  end
  vim.system(
    vim.list_extend({ "git", "-C", root }, args),
    { text = false },
    vim.schedule_wrap(function(out)
      if out.code ~= 0 then
        return Lumen.error(out.stderr or "Git failed")
      end
      done(out.stdout or "")
    end)
  )
end

function M.run(args)
  local sub = args[1]
  if sub == "worktrees" then
    return git(Lumen.root.git(), { "worktree", "list", "--porcelain", "-z" }, function(text)
      local items = M.worktrees(text)
      local left = #items
      if left == 0 then
        return select(items)
      end
      for _, item in ipairs(items) do
        vim.system(
          { "git", "-C", item.dir, "status", "--porcelain", "-uno" },
          { text = true },
          vim.schedule_wrap(function(out)
            item.status = out.code ~= 0 and "unavailable" or (out.stdout == "" and "clean" or "modified")
            left = left - 1
            if left == 0 then
              select(items)
            end
          end)
        )
      end
    end)
  elseif sub == "create" then
    local root = Lumen.root.git()
    return vim.ui.input({ prompt = "New branch " }, function(branch)
      if not branch or branch == "" then
        return
      end
      vim.ui.input({ prompt = "New worktree directory ", default = root .. "-" .. branch:gsub("/", "-") }, function(dir)
        if not dir or dir == "" then
          return
        end
        dir = vim.fn.fnamemodify(dir, ":p")
        if vim.uv.fs_stat(dir) then
          return Lumen.warn("Choose a new directory")
        end
        git(root, { "worktree", "add", "-b", branch, "--", dir, "HEAD" }, function()
          open(dir)
        end)
      end)
    end)
  end
  if not Lumen.has("persistence.nvim") then
    return Lumen.warn("Workspace sessions require persistence.nvim")
  end
  local p = require("persistence")
  M.setup()
  local id, dir, branch = current()
  if sub == "restore" then
    if vim.fn.filereadable(id) == 1 then
      return p.load()
    end
    return Lumen.notify("No saved session for this checkout")
  end
  if sub == "save" then
    p.save()
    M.save()
    return Lumen.notify("Saved workspace " .. dir)
  elseif sub == "pin" then
    local name = api.nvim_buf_get_name(0)
    if vim.bo.buftype ~= "" or name == "" then
      return Lumen.warn("Choose a file to pin")
    end
    local pinned = false
    if
      state.change(file, function(data)
        local info = type(data[id]) == "table" and data[id] or { dir = dir, branch = branch }
        local pins = state.strings(info.pins)
        local index = vim.fn.index(pins, name)
        if index < 0 then
          pins[#pins + 1] = name
          pinned = true
        else
          table.remove(pins, index + 1)
        end
        info.pins = pins
        data[id] = info
      end)
    then
      Lumen.notify((pinned and "Pinned " or "Unpinned ") .. name)
    end
    return
  elseif sub == "terminals" or sub == "pins" then
    local items = state.strings(entry(id)[sub])
    if #items == 0 then
      return Lumen.notify("No saved " .. sub)
    end
    return vim.ui.select(items, { prompt = sub }, function(name)
      if name and sub == "terminals" then
        Lumen.terminal(name)
      elseif name then
        vim.cmd.edit(vim.fn.fnameescape(name))
      end
    end)
  end
  local items = {}
  local all = state.read(file)
  for _, session in ipairs(p.list()) do
    local item = all[session]
    if type(item) == "table" and type(item.dir) == "string" then
      items[#items + 1] = item
    end
  end
  select(items)
end
return M
