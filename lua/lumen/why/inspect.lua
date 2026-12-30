local M = {}

function M.key(lhs, mode)
  mode = mode or "n"
  local lines = { "# Key · `" .. lhs .. "` (" .. mode .. ")" }
  local key = vim.keycode((lhs:gsub("<[Ll]eader>", function()
    return vim.g.mapleader or "\\"
  end)))
  local found = 0
  for _, scope in ipairs({ "buffer", "global" }) do
    local maps = scope == "buffer" and vim.api.nvim_buf_get_keymap(0, mode) or vim.api.nvim_get_keymap(mode)
    for _, map in ipairs(maps) do
      if map.lhsraw == key or vim.keycode(map.lhs) == key then
        found = found + 1
        lines[#lines + 1] = ("## %s · %s"):format(scope, found == 1 and "active" or "shadowed")
        lines[#lines + 1] = map.desc or map.rhs or "Lua callback"
        if type(map.callback) == "function" then
          local src = debug.getinfo(map.callback, "S")
          lines[#lines + 1] = ("%s:%d"):format(src.source:gsub("^@", ""), src.linedefined)
        elseif map.rhs then
          lines[#lines + 1] = "Runs `" .. map.rhs .. "`"
        end
      end
    end
  end
  if found == 0 then
    lines[#lines + 1] = "No mapping in this mode. This may be a built-in key or require an attached server."
  end
  return lines
end

-- A disabled pack never registers its servers with vim.lsp. Explain the
-- missing registration instead of treating that server's name as a mapping.
function M.server_pack(name)
  if not name:match("^[%w_]+$") or #name < 3 then
    return
  end
  local packs = require("lumen.packs")
  local enabled = packs.enabled()
  local owner
  for _, pack in ipairs(packs.available()) do
    local spec = packs.get(pack)
    if spec and spec.servers and spec.servers[name] then
      if enabled[pack] then
        return pack, true
      end
      owner = owner or pack
    end
  end
  return owner, false
end

function M.topic(topic, buf, mode)
  local config = require("lumen.config")
  if topic == "wrap" then
    local localval = vim.wo.wrap
    local key = "toggle.wrap:" .. vim.bo[buf].filetype
    local saved = require("lumen.state").read(require("lumen.remember").file)[key]
    local lines =
      { "# Wrap", "Current window · " .. tostring(localval), "Global default · " .. tostring(vim.go.wrap) }
    if config.remember and type(saved) == "table" then
      lines[#lines + 1] = "Remembered for " .. vim.bo[buf].filetype .. " · " .. tostring(saved.value)
    end
    local out = vim.api.nvim_exec2("verbose setlocal wrap?", { output = true }).output
    vim.list_extend(lines, vim.split(out, "\n", { trimempty = true }))
    lines[#lines + 1] = "Toggle with `<leader>uw`"
    return lines
  elseif topic == "slow" then
    local stats = require("lazy").stats()
    local lines =
      { "# Performance", ("%d lines · %d loaded plugins"):format(vim.api.nvim_buf_line_count(buf), stats.loaded) }
    for _, mod in ipairs({ "statusline", "tabline", "winbar" }) do
      local ui = package.loaded["lumen.ui." .. mod]
      if ui then
        local start = vim.uv.hrtime()
        for _ = 1, 10 do
          ui.render()
        end
        lines[#lines + 1] = ("%s · %.1f µs per render (10 samples)"):format(mod, (vim.uv.hrtime() - start) / 10000)
      end
    end
    lines[#lines + 1] = "Inspect plugin load times with `:Lumen profile`"
    return lines
  elseif topic == "project" then
    local p = Lumen.project(buf)
    local lines =
      { "# Project", "Editor root · " .. p.root, "Workspace · " .. p.workspace_root, "Package · " .. p.package_root }
    if p.git_root then
      lines[#lines + 1] = "Git · " .. p.git_root
    end
    vim.list_extend(lines, require("lumen.detect").preview(p, p.packs))
    return lines
  elseif config.defaults[topic] ~= nil and topic ~= "diagnostics" then
    return {
      "# " .. topic,
      "Source · " .. config.source(topic),
      "Configured · " .. vim.inspect(config[topic]):gsub("\n", " "),
      "Default · " .. vim.inspect(config.defaults[topic]):gsub("\n", " "),
    }
  end
  return M.key(topic, mode)
end
return M
