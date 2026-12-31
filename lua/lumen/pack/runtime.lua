--- resolved `opts` of a plugin spec (what its config would get), or {}
local function spec_opts(plugin)
  local p = require("lazy.core.config").plugins[plugin]
  return p and require("lazy.core.plugin").values(p, "opts", false) or {}
end

--- load a plugin now, unless it is disabled or missing
local function load(plugin)
  local p = require("lazy.core.config").plugins[plugin]
  if not p then
    return false
  end
  if not p._.loaded then
    require("lazy").load({ plugins = { plugin } })
  end
  return true
end

--- Turn on packs in the running Neovim: servers, parsers, Mason tools, formatters and linters all
--- have runtime APIs. Packs that add plugins can't be applied live (lazy.nvim builds its plugin list
--- once): those are returned, and need a restart.
---@param names string[] packs that just got enabled, with the packs they extend (see M.changed)
---@return string[] restart packs that only take effect after a restart
return function(M, names, active)
  local set = {}
  for _, name in ipairs(names) do
    set[name] = true
  end
  local restart = {}
  local detect = {}
  local servers, parsers, tools, formatters, formatter_opts, linters = {}, {}, {}, {}, {}, {}
  for _, name in ipairs(M.ordered(set)) do
    local p = M.get(name)
    if p and p.plugins and #p.plugins > 0 then
      restart[#restart + 1] = name
    elseif p then
      active[name] = true
      if p.setup then
        for _, ft in ipairs(p.ft or {}) do
          detect[ft] = true
        end
        local ok, err = pcall(p.setup)
        if not ok then
          Lumen.error(("pack `%s` setup failed:\n%s"):format(name, err))
        end
      end
      servers = vim.tbl_deep_extend("force", servers, p.servers or {})
      vim.list_extend(parsers, p.parsers or {})
      vim.list_extend(tools, p.tools or {})
      formatters = vim.tbl_extend("force", formatters, p.formatters or {})
      formatter_opts = vim.tbl_deep_extend("force", formatter_opts, p.formatter_opts or {})
      linters = vim.tbl_extend("force", linters, p.linters or {})
    end
  end

  if next(servers) and load("nvim-lspconfig") then
    -- your own server settings (lua/plugins/) win over the pack's, as they do at startup
    local yours = spec_opts("nvim-lspconfig").servers or {}
    for name, server in pairs(servers) do
      if yours[name] ~= nil then
        servers[name] = type(yours[name]) == "table" and vim.tbl_deep_extend("force", server, yours[name])
          or yours[name]
      end
    end
    require("lumen.lsp").add(servers)
  end
  if #tools > 0 then
    require("lumen.lsp").install(tools)
  end
  if #parsers > 0 and load("nvim-treesitter") then
    local ts = require("lumen.treesitter")
    ts.ensure(parsers)
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].filetype ~= "" then
        ts.attach(b)
      end
    end
  end
  -- formatters and linters: only fill filetypes nobody configured yet (yours or another pack's)
  if (next(formatters) or next(formatter_opts)) and load("conform.nvim") then
    local conform = require("conform")
    for ft, list in pairs(formatters) do
      conform.formatters_by_ft[ft] = conform.formatters_by_ft[ft] or list
    end
    for name, opts in pairs(formatter_opts) do
      conform.formatters[name] = conform.formatters[name] or opts
    end
  end
  if next(linters) and load("nvim-lint") then
    local lint = require("lint")
    for ft, list in pairs(linters) do
      lint.linters_by_ft[ft] = lint.linters_by_ft[ft] or list
    end
  end
  -- Only upgrade a generic filetype when the newly added rule is more specific.
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == "" then
      local ft = vim.bo[b].filetype
      if ft == "" then
        vim.api.nvim_buf_call(b, function()
          vim.cmd("filetype detect")
        end)
      elseif ft == "yaml" and next(detect) then
        local match = vim.filetype.match({ buf = b })
        if match and detect[match] and match ~= ft then
          vim.bo[b].filetype = match
        end
      end
    end
  end
  vim.api.nvim_exec_autocmds("User", { pattern = "LumenPacksChanged", modeline = false })
  return restart
end
