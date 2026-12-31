-- Self-contained so even a broken lazy.nvim or Lumen checkout can be recovered.
local M = {}
local base = vim.fn.stdpath("state") .. "/lumen/snapshots"
local function git(dir, ...)
  local cmd = { "git", "-C", dir, "-c", "core.hooksPath=/dev/null", ... }
  local out = vim.system(cmd, { text = true, env = { GIT_NO_LAZY_FETCH = "1" } }):wait(15000)
  assert(out.code == 0, dir .. " " .. (out.stderr or "Git timed out"))
  return vim.trim(out.stdout)
end

function M.restore(path, root, lockfile)
  root = root or vim.fn.stdpath("data") .. "/lazy"
  lockfile = lockfile or vim.fn.stdpath("config") .. "/lazy-lock.json"
  local lines = vim.fn.readfile(path)
  local data = vim.json.decode(table.concat(lines, "\n"))
  assert(type(data) == "table" and next(data), "Empty snapshot")
  local steps = {}
  for name, info in pairs(data) do
    assert(type(name) == "string" and name:match("^[%w_.-]+$") and name ~= "." and name ~= "..", "Invalid plugin name")
    local sha = info.commit
    assert(type(sha) == "string" and #sha == 40 and sha:match("^%x+$"), "Invalid revision for " .. name)
    local dir = root .. "/" .. name
    if vim.uv.fs_stat(dir) then
      assert(
        vim.uv.fs_lstat(dir).type == "directory"
          and vim.uv.fs_realpath(git(dir, "rev-parse", "--show-toplevel")) == vim.uv.fs_realpath(dir),
        "Unexpected checkout " .. dir
      )
      local old = git(dir, "rev-parse", "HEAD")
      if old ~= sha then
        assert(git(dir, "status", "--porcelain") == "", "Local changes in " .. dir)
        assert(git(dir, "cat-file", "-t", sha) == "commit", "Missing commit for " .. name)
        local branch = git(dir, "branch", "--show-current")
        steps[#steps + 1] = { dir = dir, sha = sha, old = old, branch = branch }
      end
    end
  end
  local target = vim.uv.fs_realpath(lockfile) or lockfile
  local fd, tmp = vim.uv.fs_mkstemp(target .. ".XXXXXX")
  assert(fd, tmp)
  vim.uv.fs_close(fd)
  local done = {}
  local ok, err = pcall(function()
    assert(vim.fn.writefile(lines, tmp) == 0)
    if vim.uv.fs_stat(target) then
      local backup = vim.fn.stdpath("state") .. "/lumen"
      vim.fn.mkdir(backup, "p")
      assert(vim.uv.fs_copyfile(target, backup .. "/before-recovery-" .. vim.uv.hrtime() .. ".json"))
    end
    for _, step in ipairs(steps) do
      git(step.dir, "checkout", "--no-overwrite-ignore", "--detach", step.sha)
      table.insert(done, 1, step)
    end
    assert(vim.uv.fs_rename(tmp, target))
  end)
  if not ok then
    vim.uv.fs_unlink(tmp)
    for _, step in ipairs(done) do
      local back, msg = pcall(git, step.dir, "checkout", step.branch ~= "" and step.branch or step.old)
      if not back then
        err = err .. "\n" .. msg
      end
    end
    error(err)
  end
  return #steps
end

function M.setup()
  vim.o.loadplugins = false
  vim.opt.rtp = { vim.env.VIMRUNTIME }
  vim.api.nvim_create_user_command("LumenConfig", function()
    vim.cmd.edit(vim.fn.fnameescape(vim.fn.stdpath("config") .. "/lua/config/lumen.lua"))
  end, {})
  vim.api.nvim_create_user_command("LumenRollback", function()
    local paths = vim.fn.glob(base .. "/lock-*.json", false, true)
    if #paths == 0 then
      return vim.notify("No Lumen snapshots")
    end
    vim.ui.select(vim.fn.reverse(paths), {
      prompt = "Restore a plugin snapshot",
      format_item = function(path)
        return vim.fs.basename(path)
      end,
    }, function(path)
      if not path then
        return
      end
      if vim.fn.confirm("Restore installed plugins and replace the starter lockfile?", "&Restore\n&Cancel", 2) ~= 1 then
        return
      end
      local ok, count = pcall(M.restore, path)
      if ok then
        vim.notify(("Restored %d checkouts. Restart normally and run :TSUpdate."):format(count))
      else
        vim.notify(tostring(count), vim.log.levels.ERROR)
      end
    end)
  end, {})
  vim.notify("Lumen safe mode · :LumenConfig to edit preferences · :LumenRollback to recover plugins")
end
return M
