local M = {}
--- lazy.nvim's lockfile: its `lockfile` option, which defaults to <config>/lazy-lock.json
local function lockfile()
  local ok, Config = pcall(require, "lazy.core.config")
  local path = ok and Config.options and Config.options.lockfile
  return path or (vim.fn.stdpath("config") .. "/lazy-lock.json")
end
local snap_dir = vim.fn.stdpath("state") .. "/lumen/snapshots"
local KEEP = 15

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return
  end
  local s = f:read("*a")
  f:close()
  return s
end

local function write(path, s)
  require("lumen.state").write(vim.uv.fs_realpath(path) or path, s)
end

--- lazy.nvim caches lazy-lock.json in memory, and its load() is a no-op once it has run, so
--- restore() would silently use the old commits. Write the file and set the cache to match.
local function write_lock(content)
  write(lockfile(), content)
  local ok, data = pcall(vim.json.decode, content)
  if ok and type(data) == "table" then
    pcall(function()
      local Lock = require("lazy.manage.lock")
      Lock.lock, Lock._loaded = data, true
    end)
  end
end

local function decode(s)
  local ok, data = pcall(vim.json.decode, s or "")
  return ok and type(data) == "table" and data or {}
end

---@return string? path
function M.snapshot()
  local s = read(lockfile())
  if not s then
    return
  end
  -- an update that changed nothing would otherwise add a duplicate every time and, after KEEP
  -- of them, evict every snapshot worth rolling back to
  local newest = M.snapshots()[1]
  if newest and read(newest.path) == s then
    return newest.path
  end
  local path = ("%s/lock-%s.json"):format(snap_dir, os.date("%Y%m%d-%H%M%S"))
  local suffix = 0
  local base = path:sub(1, -6)
  while vim.uv.fs_stat(path) do
    suffix = suffix + 1
    path = ("%s~%06d.json"):format(base, suffix)
  end
  write(path, s)
  local all = M.snapshots()
  for i = KEEP + 1, #all do
    os.remove(all[i].path)
  end
  return path
end

---@return {path:string, date:string}[] newest first
function M.snapshots()
  local out = {}
  for _, path in ipairs(vim.fn.glob(snap_dir .. "/lock-*.json", false, true)) do
    local y, mo, d, h, mi, se = path:match("lock%-(%d%d%d%d)(%d%d)(%d%d)%-(%d%d)(%d%d)(%d%d)[~%d]*%.json$")
    if y then
      out[#out + 1] = { path = path, date = ("%s-%s-%s %s:%s:%s"):format(y, mo, d, h, mi, se) }
    end
  end
  table.sort(out, function(a, b)
    return a.path > b.path
  end)
  return out
end

--- plugins whose commit differs between two lockfile contents
local function changed(before, after)
  local a, b = decode(before), decode(after)
  local names = {}
  for name, info in pairs(b) do
    if not a[name] or a[name].commit ~= info.commit then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

M.lockfile, M.read, M.write_lock, M.decode, M.changed = lockfile, read, write_lock, decode, changed
return M
