-- Task runner: discovers project tasks and runs them in a terminal split or in the
-- background (errors → quickfix). The last task per project is one key away.
--
-- Sources: package.json (npm/pnpm/yarn/bun), deno.json, Makefile, justfile, Cargo,
-- go, uv/pytest, composer, mix, gradle, maven, dotnet, zig, cmake, docker compose,
-- .vscode/tasks.json, plus `tasks = {}` from lua/config/lumen.lua and the project's .lumen.lua.

local M = {}

---@class lumen.Task
---@field name string
---@field cmd string
---@field cwd string
---@field source string

local state_file = vim.fn.stdpath("state") .. "/lumen/tasks.json"

---@type table<string, {name:string, started:number}>
M.running = {}
-- Put each shell in its own process group on POSIX. Stopping only the shell
-- leaves build tools and watchers alive, still holding the output pipes.
local groups = vim.fn.has("win32") == 0
if groups then
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("lumen_task_exit", { clear = true }),
    callback = function()
      for _, run in pairs(M.running) do
        M.cancel(run)
      end
    end,
  })
end

local providers = require("lumen.tasks.providers")
M.discover = providers.discover
M.strip_jsonc = providers.strip_jsonc

-- ── last task per project ────────────────────────────────────

function M.last()
  local entry = require("lumen.state").read(state_file)[Lumen.root()]
  if
    type(entry) == "table"
    and type(entry.cmd) == "string"
    and type(entry.name) == "string"
    and type(entry.cwd) == "string"
  then
    return entry
  end
end

local function remember(task, mode, root)
  require("lumen.state").change(state_file, function(all)
    all[root or Lumen.root()] = vim.tbl_extend("force", task, { mode = mode })
  end)
end

-- ── running ──────────────────────────────────────────────────

local term ---@type snacks.win?
local term_win ---@type integer?

local function esc(s)
  return (s:gsub("%%", "%%%%"))
end

-- `cwd = "~/proj"` from the user's config: neither vim.system nor the terminal expand `~`
---@param task lumen.Task
local function normalize(task)
  return vim.tbl_extend("force", task, { cwd = vim.fs.normalize(task.cwd) })
end

---@param task lumen.Task
function M.run_terminal(task)
  task = normalize(task)
  remember(task, "terminal")
  local winbar = ("%%#LumenWinbarFile#  %s  %%#LumenWinbar#%s"):format(esc(task.name), esc(task.cmd))
  if not _G.Snacks then
    -- snacks.nvim disabled: a plain terminal split at the bottom
    if term_win and vim.api.nvim_win_is_valid(term_win) then
      vim.api.nvim_win_close(term_win, true)
    end
    vim.cmd("botright " .. math.max(8, math.floor(vim.o.lines * 0.3)) .. "new")
    term_win = vim.api.nvim_get_current_win()
    vim.wo[term_win].winbar = winbar
    vim.fn.jobstart(task.cmd, { term = true, cwd = task.cwd })
    vim.bo.bufhidden = "wipe"
    return
  end
  if term and term:valid() then
    term:close()
  end
  term = Snacks.terminal.open(task.cmd, {
    cwd = task.cwd,
    auto_close = false,
    start_insert = false,
    auto_insert = false,
    win = {
      position = "bottom",
      height = 0.3,
      title = (" %s "):format(task.name),
      -- both are statusline text: a raw `%` (e.g. `date +%s`) would be eaten or error
      wo = { winbar = winbar },
    },
  })
end

-- extra errorformats on top of 'errorformat': tsc (plain and pretty), rustc/cargo (the location
-- is on a ` --> file:line:col` line after the message), python tracebacks, then the defaults
-- (gcc/clang/go/eslint-unix/ruff all use file:line:col: message)
-- (global value on purpose: buffer-local ones, e.g. cargo's, can't parse other tools)
local DIR_MARK = "lumen-task-dir: "
local function efm()
  return table.concat({
    "%D" .. DIR_MARK .. "%f",
    "%f(%l\\,%c): %trror TS%n: %m",
    "%f:%l:%c - %trror TS%n: %m",
    "%E%trror[E%n]: %m",
    "%W%tarning[%.%#]: %m",
    "%E%trror: %m",
    "%W%tarning: %m",
    "%C%*\\s--> %f:%l:%c",
    "%-C%*\\s|%.%#",
    "%-C%*\\d%*\\s|%.%#",
    "%-C%*\\s= %.%#",
    '%*\\sFile "%f"\\, line %l\\, %m',
    vim.go.errorformat,
  }, ",")
end
M._efm = efm -- for tests

---@param task lumen.Task
function M.run_background(task, root)
  task = normalize(task)
  root = root or Lumen.root()
  remember(task, "background", root)
  local id = task.cwd .. "\0" .. task.cmd
  if M.running[id] then
    return Lumen.warn(task.name .. " is already running")
  end
  local run = { name = task.name, started = vim.uv.hrtime(), root = root }
  M.running[id] = run
  -- animate the statusline spinner while anything runs
  if not M._timer then
    -- ticks are queued via schedule_wrap, so a stale one can run after the timer was closed
    local timer = assert(vim.uv.new_timer())
    M._timer = timer
    timer:start(
      0,
      120,
      vim.schedule_wrap(function()
        if timer:is_closing() then
          return
        end
        vim.cmd.redrawstatus()
        if not next(M.running) then
          timer:stop()
          timer:close()
          if M._timer == timer then
            M._timer = nil
          end
        end
      end)
    )
  end
  -- 'shellcmdflag', not a fixed `-c`: cmd.exe wants `/s /c`, PowerShell `-Command`
  local argv = { vim.o.shell }
  vim.list_extend(argv, vim.split(vim.o.shellcmdflag, "%s+", { trimempty = true }))
  argv[#argv + 1] = task.cmd
  -- vim.system throws right away for a missing cwd or shell: don't leave the task "running"
  local ok, job = pcall(vim.system, argv, { cwd = task.cwd, text = true, detach = groups }, function(out)
    vim.schedule(function()
      local secs = (vim.uv.hrtime() - run.started) / 1e9
      M.running[id] = nil
      require("lumen.tasks.history").record(root, task, secs, out.code, run.cancelled)
      if run.cancelled then
        vim.cmd.redrawstatus()
        return Lumen.notify("Cancelled " .. task.name)
      end
      if run.pending and M.watching == run.pending then
        M.run_background(run.pending, root)
      end
      vim.cmd.redrawstatus()
      -- split the streams apart: stdout without a final newline must not swallow stderr's first line
      -- relative paths are relative to the task's folder, not Neovim's cwd: the first line puts
      -- it on 'errorformat's directory stack (%D in efm())
      local lines = { DIR_MARK .. task.cwd }
      vim.list_extend(lines, vim.split(out.stdout or "", "\n", { trimempty = true }))
      vim.list_extend(lines, vim.split(out.stderr or "", "\n", { trimempty = true }))
      vim.fn.setqflist({}, " ", { title = task.name, lines = lines, efm = efm() })
      -- summaries such as cargo's "error: could not compile" parse as entries without a file
      local items, valid = vim.fn.getqflist(), 0
      -- the directory line (always the first) leaves an invalid entry of its own
      if items[1] and items[1].valid == 0 then
        table.remove(items, 1)
      end
      for _, e in ipairs(items) do
        if e.valid == 1 and e.bufnr == 0 then
          e.valid = 0
        end
        valid = valid + e.valid
      end
      vim.fn.setqflist({}, "r", { items = items })
      require("lumen.tasks.history").locations[root] = items
      if out.code == 0 then
        Lumen.notify(("✓ %s finished in %.1fs"):format(task.name, secs))
      else
        vim.notify(
          ("✗ %s failed (exit %d) after %.1fs — %d locations in quickfix"):format(task.name, out.code, secs, valid),
          vim.log.levels.ERROR,
          { title = "Lumen" }
        )
        vim.cmd("botright copen")
      end
    end)
  end)
  if ok then
    run.job = job
  else
    M.running[id] = nil
    Lumen.error(("%s: %s"):format(task.name, job))
  end
end

function M.cancel(run)
  if not run or not run.job or run.job:is_closing() then
    return
  end
  run.cancelled = true
  if groups and vim.uv.kill(-run.job.pid, 15) then
    return
  end
  run.job:kill(15)
end

function M.control()
  local items = vim.tbl_values(M.running)
  if #items == 0 then
    return Lumen.notify("No background tasks running")
  end
  vim.ui.select(items, {
    prompt = "Cancel a background task",
    format_item = function(r)
      return r.name .. " · " .. r.root
    end,
  }, M.cancel)
end

function M.status()
  local names = {}
  for _, r in pairs(M.running) do
    names[#names + 1] = r.name
  end
  return table.concat(names, ", ")
end

-- ── watch: re-run a task in the background whenever a file in its project is saved ──

---@type lumen.Task?
M.watching = nil
local watch_group

---@param task? lumen.Task the task to watch (default: the project's last task); nil toggles off
function M.watch(task)
  if watch_group then
    vim.api.nvim_del_augroup_by_id(watch_group)
    watch_group = nil
    local was = M.watching
    M.watching = nil
    vim.cmd.redrawstatus()
    if not task then
      return Lumen.notify(("Stopped watching %s"):format(was and was.name or "the task"))
    end
  end
  task = task or M.last()
  if not task then
    return Lumen.warn("No task to watch yet — run one first (<leader>rt)")
  end
  task = normalize(task)
  M.watching = task
  local root = Lumen.root()
  watch_group = vim.api.nvim_create_augroup("lumen_task_watch", { clear = true })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = watch_group,
    callback = function(ev)
      local file = vim.fs.normalize(vim.fn.fnamemodify(ev.match, ":p"))
      if file:sub(1, #task.cwd + 1) ~= task.cwd .. "/" then
        return
      end
      local run = M.running[task.cwd .. "\0" .. task.cmd]
      if run then
        run.pending = task
      else
        M.run_background(task, root)
      end
    end,
  })
  vim.cmd.redrawstatus()
  Lumen.notify(("Watching: `%s` re-runs on every save in %s"):format(task.name, vim.fn.fnamemodify(task.cwd, ":~")))
end

---@param task lumen.Task
---@param mode? "terminal"|"background"
function M.run(task, mode)
  if mode == "background" then
    M.run_background(task)
  else
    M.run_terminal(task)
  end
end

function M.rerun()
  local last = M.last()
  if not last then
    return M.pick()
  end
  M.run(last, last.mode)
end

function M.pick()
  return require("lumen.tasks.picker")(M)
end
return M
