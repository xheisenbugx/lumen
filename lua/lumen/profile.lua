-- Portable preferences. Never load Lua, tasks, project trust or arbitrary plugin
-- revisions from an import. The version inventory is for comparing environments.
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
      tools[vim.fn.fnamemodify(path, ":h:t")] = source.version or source.id or "installed"
    end
  end
  return plugins, tools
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
  local lines =
    { "Import profile   ·   Enter apply   ·   q cancel", "", "Enable globally (existing packs stay enabled)" }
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
  lines[#lines + 1] = "Differences from local versions (informational only)"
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
