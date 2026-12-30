-- Short, synchronous read-modify-write transactions. Each Neovim merges only its own
-- changes. Readers always see a complete document, even if the writer exits early.
local M = {}
local uv = vim.uv
M.delete = {}

function M.read(path)
  local f = io.open(path, "rb")
  if not f then
    return {}
  end
  local raw = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, raw)
  if ok and type(data) == "table" then
    return data
  end
  return {}, "Invalid JSON"
end

function M.write(path, contents)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local fd, tmp = uv.fs_mkstemp(path .. ".XXXXXX")
  assert(fd, tmp)
  local n, err = uv.fs_write(fd, contents, 0)
  local closed = uv.fs_close(fd)
  if n == #contents and closed then
    local ok
    ok, err = uv.fs_rename(tmp, path)
    if ok then
      return
    end
  end
  uv.fs_unlink(tmp)
  error(err or "Incomplete write to " .. path)
end

function M.update(path, edit)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local lock = path .. ".lock"
  local fd, err
  for _ = 1, 25 do
    fd, err = uv.fs_open(lock, "wx", 384)
    if fd or not err:find("EEXIST") then
      break
    end
    local stat = uv.fs_stat(lock)
    if stat and os.time() - stat.mtime.sec > 60 then
      uv.fs_unlink(lock)
    end
    uv.sleep(2)
  end
  if not fd then
    return nil, err
  end
  uv.fs_close(fd)
  local ok, result = pcall(function()
    local data, bad = M.read(path)
    if bad then
      local backup = path .. ".invalid-" .. uv.hrtime()
      assert(uv.fs_rename(path, backup))
      vim.schedule(function()
        vim.notify("Lumen saved unreadable state to " .. backup, vim.log.levels.WARN)
      end)
    end
    data = edit(data) or data
    if data == M.delete then
      if uv.fs_stat(path) then
        assert(uv.fs_unlink(path))
      end
    else
      M.write(path, vim.json.encode(data))
    end
    return data
  end)
  uv.fs_unlink(lock)
  if not ok then
    return nil, result
  end
  return result
end

function M.change(path, edit)
  local data, err = M.update(path, edit)
  if not data then
    Lumen.error("Could not save " .. path .. "\n" .. tostring(err))
  end
  return data
end

function M.strings(list)
  if type(list) ~= "table" or not vim.islist(list) then
    return {}
  end
  return vim.tbl_filter(function(s)
    return type(s) == "string" and s ~= ""
  end, list)
end
return M
