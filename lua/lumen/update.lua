-- :Lumen update — updates with a safety net.
--   1. snapshot lazy-lock.json
--   2. sync plugins, update parsers (to the revisions the new nvim-treesitter pins) & Mason registries
--   3. verify in a fresh headless Neovim: every plugin loads, no errors
--   4. if verification fails, offer a one-key rollback to the snapshot
--   5. show what's new in Lumen (NEWS.md) when Lumen itself moved
-- :Lumen rollback — restore any earlier snapshot (parsers follow nvim-treesitter back).

local M = {}
local snapshots = require("lumen.update.snapshots")
local read, lockfile, decode, write_lock, changed =
  snapshots.read, snapshots.lockfile, snapshots.decode, snapshots.write_lock, snapshots.changed
M.snapshot, M.snapshots = snapshots.snapshot, snapshots.snapshots
require("lumen.update.verify")(M)
require("lumen.update.news")(M, read)
require("lumen.update.rollback")(M, read, write_lock, lockfile, changed)

--- Bring parsers in line with the installed nvim-treesitter (it pins their revisions), then `cb`.
--- Runs after plugins move either way: an update, and a rollback, which would otherwise leave
--- parsers newer than the queries that came back with nvim-treesitter.
---@param cb? fun()
---@param summary? boolean report "All parsers are up-to-date" and such (default true)
function M.update_parsers(cb, summary)
  cb = cb or function() end
  local ok, nts = pcall(require, "nvim-treesitter")
  if not ok or type(nts.update) ~= "function" then
    return cb()
  end
  local task_ok, task = pcall(nts.update, nil, { summary = summary ~= false })
  if task_ok and type(task) == "table" and type(task.await) == "function" then
    task:await(vim.schedule_wrap(cb))
  else
    cb()
  end
end

-- Lumen's version before this update, for "what's new" afterwards
local old_version ---@type string?

--- after plugins changed: parsers, Mason, then verify in a clean Neovim and offer rollback
---@param before string? lockfile content before the update
---@param snap string? snapshot path
local function finish(before, snap)
  pcall(vim.cmd, "MasonUpdate")
  -- the verification must see the parsers this update ends with, so it waits for them
  M.update_parsers(function()
    local after = read(lockfile())
    local names = changed(before, after)
    M.show_news(old_version)
    old_version = nil
    if #names == 0 then
      return Lumen.notify("✓ Everything is up to date")
    end
    local count = #names == 1 and "1 plugin" or (#names .. " plugins")
    Lumen.notify(("Verifying %s in a clean Neovim…"):format(count))
    M.verify(function(ok, errors)
      if ok then
        Lumen.notify(("✓ Update verified — %s updated:\n%s"):format(count, table.concat(names, ", ")))
        require("lumen.packs").prompt_restart("Update complete")
        return
      end
      vim.notify(
        "✗ Update broke something:\n" .. table.concat(errors, "\n"):sub(1, 1200),
        vim.log.levels.ERROR,
        { title = "Lumen update" }
      )
      if not snap then
        return
      end
      vim.ui.select(
        { "Roll back", "Keep the update" },
        { prompt = "Lumen: roll back to the snapshot?" },
        function(choice)
          if choice == "Roll back" then
            M.restore(snap)
          end
        end
      )
    end)
  end)
end

-- The bundled release ranges are resolved when building lumen-lock.json.
local ranges = { ["blink.cmp"] = "1.*", ["sqmeow.nvim"] = "*" }

function M.user_pinned(name, plugin)
  return plugin.pin or plugin.commit or plugin.tag or (plugin.version and plugin.version ~= ranges[name])
end

--- Apply the vetted versions to the user's lockfile.
--- Plugins in both move to the vetted commit; plugins only the user has ("extras", e.g. their own
--- plugins) are returned so they can update to latest; vetted plugins the user doesn't use are skipped.
--- Plugins that aren't in lazy.nvim's plugin list (disabled with `enabled = false`, or left over
--- from a disabled pack: lazy keeps them in the lockfile) are left alone: lazy's restore/update
--- would crash on them. Plugins whose spec picks its own version (`commit`, `tag`, `pin`,
--- `version`, e.g. Lumen's nvim-treesitter pin for Neovim 0.11) aren't pinned to the vetted
--- commit either: they go with the extras, whose update respects those settings.
---@param current table<string, {branch:string, commit:string}> the user's lazy-lock.json
---@param vetted table<string, {branch:string, commit:string}> Lumen's lumen-lock.json
---@param plugins? table<string, table> lazy.nvim's plugins (default: require("lazy.core.config").plugins)
---@return table merged, string[] pinned, string[] extras
function M.merge_lock(current, vetted, plugins)
  plugins = plugins or require("lazy.core.config").plugins
  local merged, pinned, extras = vim.deepcopy(current), {}, {}
  for name, info in pairs(current) do
    local plugin = plugins[name]
    local own_version = plugin and M.user_pinned(name, plugin)
    if name == "lumen" or not plugin then
      -- keep its entry as it is
    elseif vetted[name] and vetted[name].commit and not own_version then
      merged[name] = { branch = vetted[name].branch or info.branch, commit = vetted[name].commit }
      pinned[#pinned + 1] = name
    else
      extras[#extras + 1] = name
    end
  end
  table.sort(pinned)
  table.sort(extras)
  return merged, pinned, extras
end

-- Like rollback, update both the file and lazy's sticky cache. Limit
-- restore to the selected plugins and verify real checkouts afterwards.
function M.restore_versions(targets)
  local plugins = require("lazy.core.config").plugins
  local current = decode(read(lockfile()))
  local names = vim.tbl_keys(targets)
  assert(#names > 0, "No plugin versions selected")
  for name, sha in pairs(targets) do
    local p = plugins[name]
    assert(
      p and not p._.is_local and not M.user_pinned(name, p) and current[name] and #sha == 40 and sha:match("^%x+$"),
      "Invalid target " .. name
    )
    current[name].commit = sha
  end
  local snap = assert(M.snapshot(), "Missing plugin lock")
  write_lock(vim.json.encode(current))
  require("lazy.manage").restore({ plugins = names, wait = true, show = false })
  for name, sha in pairs(targets) do
    local actual = require("lazy.manage.git").info(plugins[name].dir)
    assert(actual and actual.commit == sha, "Restore failed for " .. name .. ". Use :Lumen rollback with " .. snap)
  end
end

--- the vetted lockfile shipped with the installed Lumen (nil until CI has published one)
function M.vetted()
  local plugin = require("lazy.core.config").plugins.lumen
  local path = plugin and plugin.dir and (plugin.dir .. "/lumen-lock.json")
  local data = path and decode(read(path))
  return data and next(data) and data or nil
end

function M.seed()
  local vetted = M.vetted()
  if not vetted then
    return Lumen.warn("Missing lumen-lock.json. New plugins have no vetted versions.")
  end
  local lock = require("lazy.manage.lock")
  lock.load()
  local missing = {}
  for name, plugin in pairs(require("lazy.core.config").plugins) do
    if not plugin._.installed and not lock.lock[name] and vetted[name] then
      missing[name] = {}
    end
  end
  local merged, pinned = M.merge_lock(missing, vetted)
  for _, name in ipairs(pinned) do
    lock.lock[name] = merged[name]
  end
end

function M.preview()
  local stable = require("lumen.config").update_channel == "stable"
  local current = decode(read(lockfile()))
  local vetted = stable and M.vetted() or {}
  if stable and not next(vetted) then
    return Lumen.warn("Missing vetted lockfile")
  end
  local target, pinned, extras = M.merge_lock(current, vetted)
  local lines = {
    "Update preview · " .. (stable and "stable" or "latest"),
    "Offline estimate. Updating Lumen may change the targets. Press q to close.",
    "",
  }
  local start = #lines
  for _, name in ipairs(pinned) do
    local old, new = current[name].commit, target[name].commit
    if old ~= new then
      lines[#lines + 1] = ("%s   %s → %s"):format(name, old:sub(1, 9), new:sub(1, 9))
    end
  end
  lines[#lines + 1] = ("%d of %d vetted plugins would change"):format(#lines - start, #pinned)
  if #extras > 0 then
    lines[#lines + 1] = "Resolved by lazy.nvim at update time"
    vim.list_extend(lines, extras)
  end
  vim.cmd("botright new")
  vim.bo.buftype, vim.bo.bufhidden, vim.bo.swapfile = "nofile", "wipe", false
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.modifiable = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true })
end

local function latest(before, snap)
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazySync",
    once = true,
    callback = function()
      finish(before, snap)
    end,
  })
  require("lazy").sync({ wait = false, show = true })
end

--- run a lazy.nvim manage step to completion, then `next`. It must block (`wait = true`): with an
--- async runner lazy may record the lockfile from the *current* commits before its checkout runs,
--- undoing the versions we just asked for.
---@param fn "update"|"restore"
---@param opts table
---@param next fun()
local function step(fn, opts, next)
  require("lazy.manage")[fn](vim.tbl_extend("force", opts, { wait = true }))
  vim.schedule(next)
end

--- stable channel: Lumen first (it carries the vetted versions), then every plugin it vetted to
--- exactly that commit, and plugins it doesn't know about to latest
local function stable(before, snap)
  local function apply()
    local vetted = M.vetted()
    if not vetted then
      return Lumen.error("Stable update stopped. Missing vetted lockfile. Check :Lumen rollback.")
    end
    local merged, pinned, extras = M.merge_lock(decode(read(lockfile())), vetted)
    write_lock(vim.json.encode(merged))
    Lumen.notify(
      ("Stable channel: %d plugins to their CI-tested versions, %d of your own to latest"):format(#pinned, #extras)
    )
    local function update_extras()
      if #extras == 0 then
        return finish(before, snap)
      end
      step("update", { plugins = extras, show = true }, function()
        finish(before, snap)
      end)
    end
    if #pinned == 0 then
      return update_extras()
    end
    step("restore", { plugins = pinned, show = true }, update_extras)
  end
  local lumen = require("lazy.core.config").plugins.lumen
  -- a local checkout (`dir =`, contributors) has nothing to fetch
  if lumen and lumen.url then
    step("update", { plugins = { "lumen" }, show = false }, apply)
  else
    apply()
  end
end

function M.update()
  old_version = require("lumen").version
  local before = read(lockfile())
  local snap = M.snapshot()
  local channel = require("lumen.config").update_channel or "stable"
  Lumen.notify(("Snapshot saved — updating (%s channel)…"):format(channel))
  if channel == "latest" then
    latest(before, snap)
  else
    stable(before, snap)
  end
end

return M
