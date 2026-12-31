-- Language packs: one small declarative file per language.
--
--   return {
--     ft = { "python" },                         -- filetypes (used for suggestions)
--     parsers = { "python" },                    -- treesitter parsers
--     servers = { basedpyright = {}, ruff = {} },-- LSP servers (vim.lsp.config tables)
--     tools = { "debugpy" },                     -- extra Mason packages
--     formatters = { python = { "ruff_format" } },
--     linters = { python = { "mypy" } },
--     plugins = { ... },                         -- extra lazy.nvim specs
--     setup = function() end,                    -- startup hook (filetype rules, …)
--     requires = { "go", { "python3", "python" } }, -- binaries Mason can't provide (any of a list)
--     extends = { "typescript" },                -- packs enabled along with this one
--   }
--
-- A pack becomes plain lazy.nvim spec fragments that extend the core plugins,
-- so packs compose, and users can still override anything in their lua/plugins/.

local M = {}
local active = {}
require("lumen.pack.registry")(M)
require("lumen.pack.state")(M)
---@class lumen.Pack
---@field ft? string[]
---@field desc? string
---@field parsers? string[]
---@field servers? table<string, table|false>
---@field tools? string[]
---@field formatters? table<string, any>
---@field formatter_opts? table<string, any>
---@field linters? table<string, string[]>
---@field plugins? LazySpec[]
---@field setup? fun() runs at startup when the pack is enabled (e.g. filetype detection)
---@field requires? (string|string[])[] binaries the pack needs on PATH; a list means "any of these"
---@field extends? string[] packs this one builds on: enabling it enables them too

-- filetypes nvim-ts-autotag handles (its configs + aliases, minus plain typescript, which has
-- no JSX): packs load it on these instead of on every file
M.autotag_ft = {
  "astro",
  "blade",
  "dot",
  "elixir",
  "eruby",
  "glimmer",
  "handlebars",
  "hbs",
  "heex",
  "html",
  "htmlangular",
  "htmldjango",
  "javascript",
  "javascript.glimmer",
  "javascript.jsx",
  "javascriptreact",
  "liquid",
  "markdown",
  "php",
  "rescript",
  "rust",
  "svelte",
  "templ",
  "twig",
  "typescript.glimmer",
  "typescript.tsx",
  "typescriptreact",
  "vento",
  "vue",
  "xml",
}

--- enabled pack names, every pack after the packs it extends: lazy.nvim merges `opts` in spec
--- order and replaces lists, so a pack's own lists (vue's vtsls `filetypes`) must come last
---@param set table<string, boolean>
---@return string[]
function M.ordered(set)
  local names, out, seen = vim.tbl_keys(set), {}, {}
  table.sort(names)
  local function visit(name)
    if seen[name] then
      return
    end
    seen[name] = true
    for _, dep in ipairs((M.get(name) or {}).extends or {}) do
      if set[dep] then
        visit(dep)
      end
    end
    out[#out + 1] = name
  end
  for _, name in ipairs(names) do
    visit(name)
  end
  return out
end

---@return LazySpec[]
function M.specs()
  local specs = {}
  active = M.enabled()
  for _, name in ipairs(M.ordered(active)) do
    local p = M.get(name)
    if p then
      if p.setup then
        local ok, err = pcall(p.setup)
        if not ok then
          vim.schedule(function()
            Lumen.error(("pack `%s` setup failed:\n%s"):format(name, err))
          end)
        end
      end
      if p.parsers then
        specs[#specs + 1] = { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = p.parsers } }
      end
      if p.servers then
        specs[#specs + 1] = { "neovim/nvim-lspconfig", opts = { servers = p.servers } }
      end
      if p.tools then
        specs[#specs + 1] = { "mason-org/mason.nvim", opts = { ensure_installed = p.tools } }
      end
      if p.formatters or p.formatter_opts then
        specs[#specs + 1] = {
          "stevearc/conform.nvim",
          opts = { formatters_by_ft = p.formatters, formatters = p.formatter_opts },
        }
      end
      if p.linters then
        specs[#specs + 1] = { "mfussenegger/nvim-lint", opts = { linters_by_ft = p.linters } }
      end
      vim.list_extend(specs, p.plugins or {})
    end
  end
  return specs
end

--- binaries a pack needs that aren't on PATH (alternatives are shown as `a / b`)
---@param pack lumen.Pack
---@return string[]
function M.missing(pack)
  local out = {}
  for _, req in ipairs(pack.requires or {}) do
    local names = type(req) == "table" and req or { req }
    local found = vim.iter(names):any(function(n)
      return vim.fn.executable(n) == 1
    end)
    if not found then
      out[#out + 1] = table.concat(names, " / ")
    end
  end
  return out
end

function M.apply(names)
  return require("lumen.pack.runtime")(M, names, active)
end

function M.pending(name, enabled)
  return (active[name] == true) ~= (enabled == true)
end

--- Enable or disable a pack, applying it right away when that's possible
---@param name string
---@param on boolean
function M.toggle(name, on)
  local before = M.enabled()
  M.set(name, on)
  local after, via = M.enabled()
  -- still on: it comes from the project's .lumen.lua, or another pack extends it
  if not on and after[name] then
    local why = via[name] and ("the `%s` pack extends it"):format(via[name])
      or (vim.tbl_contains(require("lumen.project").packs(), name) and "this project's .lumen.lua enables it")
      or "it is still enabled"
    Lumen.warn(("Pack `%s` stays on: %s"):format(name, why))
  end
  M.changed(before, after)
end

--- tell the user what a change of enabled packs needs: nothing, or a restart
---@param before table<string, boolean>
---@param after table<string, boolean>
function M.changed(before, after)
  local added, removed = {}, {}
  for name in pairs(after) do
    if not before[name] then
      added[#added + 1] = name
    end
  end
  for name in pairs(before) do
    if not after[name] then
      removed[#removed + 1] = name
    end
  end
  table.sort(added)
  table.sort(removed)
  if #added == 0 and #removed == 0 then
    return
  end
  local restart = M.apply(added)
  local live = vim.tbl_filter(function(n)
    return not vim.tbl_contains(restart, n)
  end, added)
  if #live > 0 then
    Lumen.notify(("Enabled %s — ready in this session"):format(M.quote(live)))
  end
  if #restart > 0 or #removed > 0 then
    local parts = {}
    if #restart > 0 then
      parts[#parts + 1] = ("Enabled %s (adds plugins)"):format(M.quote(restart))
    end
    if #removed > 0 then
      parts[#parts + 1] = ("Disabled %s"):format(M.quote(removed))
    end
    M.prompt_restart(table.concat(parts, " · "))
  end
end

---@param names string[]
function M.quote(names)
  return (#names == 1 and "pack " or "packs ") .. "`" .. table.concat(names, "`, `") .. "`"
end

function M.prompt_restart(msg)
  if vim.fn.exists(":restart") == 2 then
    vim.ui.select({ "Restart now", "Later" }, { prompt = msg .. " — restart to apply" }, function(choice)
      if choice == "Restart now" then
        vim.cmd("restart")
      end
    end)
  else
    Lumen.notify(msg .. "\nRestart Neovim to apply.")
  end
end

-- filetype → pack, built lazily on first use
local ft_index
local shown = {}

--- the pack that supports `ft` and isn't enabled or dismissed, if any
---@param ft string
---@return string?
function M.suggestion(ft)
  if not ft_index then
    ft_index = {}
    for _, name in ipairs(M.available()) do
      local ok, p = pcall(require, "lumen.packs." .. name)
      for _, f in ipairs(ok and p.ft or {}) do
        ft_index[f] = ft_index[f] or name
      end
    end
  end
  local name = ft_index[ft]
  if not name or M.enabled()[name] or vim.tbl_contains(M.state().dismissed, name) then
    return
  end
  return name
end

---@param name string
---@param ft string
function M.suggest_message(name, ft)
  local lines = {
    ("Lumen has a `%s` pack (LSP, formatter, parsers) for %s files"):format(name, ft),
    ("• enable: `:Lumen packs enable %s`"):format(name),
    ("• stop asking: `:Lumen packs dismiss %s`"):format(name),
  }
  local missing = M.missing(M.get(name) or {})
  if #missing > 0 then
    table.insert(lines, 2, ("• needs `%s` on your PATH"):format(table.concat(missing, "`, `")))
  end
  return table.concat(lines, "\n")
end

--- a notification, not a prompt: it must not grab the keyboard while a file opens
---@param ft string
function M.suggest(ft)
  -- headless (tests, scripts): nobody reads it
  if ft == "" or shown[ft] or #vim.api.nvim_list_uis() == 0 then
    return
  end
  shown[ft] = true
  local name = M.suggestion(ft)
  if name then
    Lumen.notify(M.suggest_message(name, ft), nil, { id = "lumen.pack_suggest", timeout = 10000 })
  end
end

function M.pick()
  return require("lumen.pack.picker")(M)
end
return M
