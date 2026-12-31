-- :Lumen settings overrides handwritten values before spec opts and project settings.
-- :Lumen setup stores workspace pack choices separately from these defaults.
---@class lumen.Config
local defaults = {
  -- "lumen" follows 'background', or pin "lumen-night" / "lumen-dawn"
  colorscheme = "lumen",
  transparent = false,
  -- italic comments & keywords
  italics = true,
  -- the glow used for focus (cursor line nr, active tab, titles, matches):
  -- amber | orange | red | rose | violet | blue | sky | cyan | teal | green | yellow | "#rrggbb"
  accent = "amber",
  -- palette overrides per variant, e.g. { night = { bg = "#000000" } }
  colors = {},
  -- tweak any highlight: function(hl, palette) hl.Comment = { fg = palette.teal } end
  on_highlights = nil,

  -- per-window breadcrumbs (path › class › function) from LSP symbols
  winbar = true,
  -- right-edge scrollbar with diagnostics / git / search / cursor marks
  scrollbar = true,
  -- extra tasks for the task runner: { { name = "deploy", cmd = "./deploy.sh" } }, plus an optional
  -- `cwd` (default: the project root). A project's .lumen.lua can add more (see lumen.project)
  tasks = {},
  -- how diagnostics show inline: "text" | "lines" (current line) | "signs"
  diagnostics = "text",

  -- language packs to enable (see :Lumen packs for the full list). A project's .lumen.lua adds to
  -- these, and packs pull in the packs they `extends`
  packs = { "lua", "json", "yaml", "toml", "markdown", "bash" },
  -- suggest a pack (in a notification) when you open a filetype it supports
  suggest_packs = true,
  -- install missing treesitter parsers on demand when opening a file
  auto_install_parsers = true,

  format_on_save = true,
  -- :Lumen update moves to: "stable" = plugin versions CI tested together with Lumen
  -- (your own extra plugins still update to latest), "latest" = newest of everything
  update_channel = "stable",
  inlay_hints = true,
  -- remember the colorscheme, the <leader>u toggles and the diagnostics display you pick, across
  -- restarts (until you change that setting here; :Lumen forget drops them all)
  remember = true,

  -- Lumen's own zero-dependency UI
  statusline = true,
  tabline = true, -- "auto" hides the line for a single file
  density = "balanced", -- compact | balanced | spacious
  icons = true, -- set false for plain Lumen UI and text icons
  high_contrast = false, -- stronger comments, gutter and borders
  reduced_motion = false, -- disable animated scrolling and transitions
  onboarding = true, -- offer the welcome menu on the first empty interactive launch
  suggest_project = true, -- one passive setup hint when project tools are detected

  -- Neovim's new message/cmdline UI (0.12+); gives a clean `cmdheight=0` look
  ui2 = true,
  smooth_scroll = true,

  leader = " ",
  localleader = "\\",

  -- integrate <C-h/j/k/l> with tmux panes when inside tmux
  tmux_navigation = true,
}

local M = {}

---@type lumen.Config
local options = vim.deepcopy(defaults)
local sources = {}
function M.source(key)
  return sources[key] or "Lumen defaults"
end

-- deep-merge `src` into `dst`, but replace lists (packs, tasks…) instead of merging them by index
local function merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" and not vim.islist(v) and type(dst[k]) == "table" and not vim.islist(dst[k]) then
      merge(dst[k], v)
    else
      dst[k] = v
    end
  end
  return dst
end

---@param mod string
local function user_module(mod)
  if not require("lumen.util").module_exists(mod) then
    return {}
  end
  local ok, res = pcall(require, mod)
  if ok then
    return type(res) == "table" and res or {}
  end
  if not tostring(res):find("module '" .. mod .. "' not found", 1, true) then
    vim.schedule(function()
      vim.notify(("Lumen: error in %s\n%s"):format(mod:gsub("%.", "/") .. ".lua", res), vim.log.levels.ERROR)
    end)
  end
  return {}
end

--- settings from your config dir: lua/config/lumen.lua (or the older lua/user/config.lua), then
--- the project's trusted .lumen.lua (see lumen.project)
local function layer(values, name)
  for k in pairs(values) do
    sources[k] = name
  end
  merge(options, values)
end

function M.load()
  sources = {}
  options = vim.deepcopy(defaults)
  layer(user_module("user.config"), "lua/user/config.lua")
  layer(user_module("config.lumen"), "lua/config/lumen.lua")
  local path = vim.fn.stdpath("state") .. "/lumen/settings.json"
  if vim.uv.fs_stat(path) then
    layer(require("lumen.settings").read(path), "managed settings")
  end
  layer(require("lumen.project").load(), ".lumen.lua")
end

-- settings needed while lazy.nvim builds the plugin list / before plugins map keys, i.e. before
-- any spec opts exist: they only work from lua/config/lumen.lua
local early = { "packs", "leader", "localleader", "ui2" }

--- runtime settings passed as `opts` on the lumen spec
---@param opts table
function M.merge(opts)
  local ignored = vim.tbl_filter(function(k)
    return opts[k] ~= nil
  end, early)
  if #ignored > 0 then
    vim.schedule(function()
      vim.notify(
        ("Lumen: `%s` in the spec opts is ignored — set it in lua/config/lumen.lua%s"):format(
          table.concat(ignored, "`, `"),
          vim.tbl_contains(ignored, "packs") and " or use :Lumen packs" or ""
        ),
        vim.log.levels.WARN
      )
    end)
    opts = vim.deepcopy(opts)
    for _, k in ipairs(ignored) do
      opts[k] = nil
    end
  end
  layer(opts, "Lumen spec opts")
  -- the project's .lumen.lua still wins over your global settings
  layer(require("lumen.project").settings(), ".lumen.lua")
end

function M.project(values)
  layer(values, ".lumen.lua")
end

M.defaults = defaults

return setmetatable(M, {
  __index = function(_, k)
    return options[k]
  end,
  __newindex = function(_, k, v)
    options[k] = v
  end,
})
