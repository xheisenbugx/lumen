-- Profiles contain data only. Restoring versions requires a second explicit choice.
local M = { path = vim.fn.stdpath("state") .. "/lumen/profile.json" }
local settings = require("lumen.settings")
local packs = require("lumen.packs")
local state = require("lumen.state")

local function inventory()
  local plugins, tools = {}, {}
  for name, item in pairs(state.read(require("lazy.core.config").options.lockfile)) do
    if type(item) == "table" and type(item.commit) == "string" then
      plugins[name] = item.commit
    end
  end
  local root = require("lumen.lsp").mason_root()
  for _, path in ipairs(vim.fn.glob(root .. "/packages/*/mason-receipt.json", false, true)) do
    local receipt = state.read(path)
    local source = receipt.source or receipt.primary_source
    if type(source) == "table" then
      tools[vim.fn.fnamemodify(path, ":h:t")] = source.version or (source.id or ""):match("@([^@?]+)") or "installed"
    end
  end
  return plugins, tools
end

M.inventory = inventory

-- Resolve by locally configured names only. A profile cannot select plugin URLs,
-- Git refs, shell commands or external Mason registries.
function M.plan(profile)
  local plugins, tools = inventory()
  local lazy = require("lazy.core.config").plugins
  local plan = { plugins = {}, tools = {}, skipped = {} }
  for kind, current in pairs({ plugins = plugins, tools = tools }) do
    if type(profile[kind]) == "table" then
      for name, value in pairs(profile[kind]) do
        if type(name) == "string" and type(value) == "string" then
          local version = value:match("^pkg:.*@([^@?]+)") or value
          if current[name] ~= version then
            local plugin = lazy[name]
            if
              kind == "plugins"
              and plugin
              and not plugin._.is_local
              and not require("lumen.update").user_pinned(name, plugin)
              and current[name]
              and #version == 40
              and version:match("^%x+$")
            then
              plan.plugins[name] = version
            elseif
              kind == "tools"
              and name:match("^[%w][%w_.-]*$")
              and #version < 100
              and version:match("^v?%d[%w.+_-]*$")
            then
              plan.tools[name] = version
            else
              plan.skipped[#plan.skipped + 1] = (name:gsub("%c", " "))
            end
          end
        end
      end
    end
  end
  table.sort(plan.skipped)
  return plan
end

function M.restore(profile)
  local plan = M.plan(profile)
  local names = vim.tbl_keys(plan.plugins)
  if #names > 0 then
    local ok, err = pcall(require("lumen.update").restore_versions, plan.plugins)
    if not ok then
      return Lumen.error(tostring(err))
    end
  end
  local left = vim.tbl_count(plan.tools)
  local failed = {}
  local function finish()
    if #failed > 0 then
      return Lumen.error("Could not restore " .. table.concat(failed, ", ") .. ". Check :MasonLog")
    end
    if #names > 0 then
      require("lumen.update").update_parsers(function()
        require("lumen.packs").prompt_restart("Profile versions restored")
      end, false)
    else
      Lumen.notify("Profile tool versions restored")
    end
  end
  if left == 0 then
    return finish()
  end
  local registry = require("mason-registry")
  registry.refresh(vim.schedule_wrap(function(ok)
    if not ok then
      return Lumen.error("Could not refresh the Mason registry")
    end
    for name, version in pairs(plan.tools) do
      local function done(success)
        if not success or select(2, inventory())[name] ~= version then
          failed[#failed + 1] = name
        end
        left = left - 1
        if left == 0 then
          finish()
        end
      end
      local started = pcall(function()
        registry.get_package(name):install({ version = version, strict = true }, vim.schedule_wrap(done))
      end)
      if not started then
        done(false)
      end
    end
  end))
end

function M.export(path)
  path = vim.fs.normalize(path or M.path)
  local function write()
    local plugins, tools = inventory()
    local names = vim.tbl_keys(packs.enabled())
    table.sort(names)
    local profile = {
      schema = 1,
      lumen = require("lumen").version,
      packs = names,
      settings = settings.read(),
      plugins = plugins,
      tools = tools,
    }
    local ok, err = pcall(state.write, path, vim.json.encode(profile) .. "\n")
    if not ok then
      return Lumen.error(err)
    end
    Lumen.notify("Profile saved to " .. path)
  end
  if vim.uv.fs_lstat(path) then
    return vim.ui.select({ "Cancel", "Replace" }, { prompt = "Replace " .. path .. "?" }, function(choice)
      if choice == "Replace" then
        write()
      end
    end)
  end
  write()
end

function M.import(path)
  local profile = state.read(vim.fs.normalize(path or M.path))
  if
    profile.schema ~= 1
    or type(profile.settings) ~= "table"
    or type(profile.packs) ~= "table"
    or not vim.islist(profile.packs)
  then
    return Lumen.error("Missing or invalid Lumen profile")
  end
  local prefs = settings.validate(profile.settings)
  local names = state.strings(profile.packs)
  if #names ~= #profile.packs or not vim.deep_equal(prefs, profile.settings) then
    return Lumen.error("Invalid profile settings or pack list")
  end
  local lines = {
    "Import profile   ·   Enter settings + packs   ·   v restore versions   ·   q cancel",
    "",
    "Enable globally (existing packs stay enabled)",
  }
  for _, name in ipairs(names) do
    if not packs.exists(name) then
      return Lumen.error("Unknown pack in profile: " .. name)
    end
    lines[#lines + 1] = "  " .. name
  end
  lines[#lines + 1] = "Merge managed settings"
  for _, key in ipairs(vim.fn.sort(vim.tbl_keys(prefs))) do
    lines[#lines + 1] = "  " .. key .. " = " .. tostring(prefs[key])
  end
  local plugins, tools = inventory()
  local plan = M.plan(profile)
  lines[#lines + 1] = "Version differences · v restores eligible versions only"
  lines[#lines + 1] = "Enable missing packs and restart before restoring their versions."
  if #plan.skipped > 0 then
    lines[#lines + 1] = "Skipped (missing, pinned, local or unsupported) · " .. table.concat(plan.skipped, ", ")
  end
  for kind, local_versions in pairs({ plugins = plugins, tools = tools }) do
    if type(profile[kind]) == "table" then
      for name, version in pairs(profile[kind]) do
        if type(name) == "string" and type(version) == "string" and local_versions[name] ~= version then
          lines[#lines + 1] = ("  %s · %s (%s → %s)")
            :format(kind, name, local_versions[name] or "missing", version)
            :gsub("%c", " ")
        end
      end
    end
  end
  vim.cmd("botright new")
  vim.bo.buftype, vim.bo.bufhidden, vim.bo.swapfile = "nofile", "wipe", false
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.modifiable = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true })
  vim.keymap.set("n", "v", function()
    if not next(plan.plugins) and not next(plan.tools) then
      return Lumen.notify("No eligible version changes")
    end
    vim.ui.select({ "Cancel", "Restore versions" }, {
      prompt = ("Trust this profile and install %d plugin revisions and %d tools? This can run third-party code."):format(
        vim.tbl_count(plan.plugins),
        vim.tbl_count(plan.tools)
      ),
    }, function(choice)
      if choice == "Restore versions" then
        vim.schedule(function()
          if not vim.deep_equal(plan, M.plan(profile)) then
            return Lumen.warn("Environment changed. Reopen the profile.")
          end
          M.restore(profile)
        end)
      end
    end)
  end, { buffer = true })
  vim.keymap.set("n", "<CR>", function()
    if not packs.enable_many(names, nil, true) then
      return
    end
    if
      not state.change(settings.path, function(current)
        return vim.tbl_extend("force", current, prefs)
      end)
    then
      return Lumen.warn("Packs saved, settings import failed")
    end
    vim.cmd.close()
    vim.schedule(function()
      packs.prompt_restart("Profile imported")
    end)
  end, { buffer = true })
end
return M
