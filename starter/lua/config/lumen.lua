-- :Lumen settings saves overrides separately. Press r and Enter to inherit a value here.
-- :Lumen setup previews project packs. :Lumen why <setting> shows its source.
-- Lumen settings. Every key is optional — delete what you don't change.
-- All options and defaults: lua/lumen/config.lua in the Lumen repo, or :help lumen-config.
-- Per-project overrides go in a `.lumen.lua` at the project root (:Lumen project, :help lumen-project).
return {
  -- "lumen" (follows 'background'), "lumen-night", "lumen-dawn",
  -- "catppuccin" (latte/mocha by 'background'), "catppuccin-latte|frappe|macchiato|mocha",
  -- or any installed scheme. Browse them live with <leader>uC.
  colorscheme = "lumen",
  transparent = false,
  italics = true,
  -- focus glow: amber orange red rose violet blue sky cyan teal green yellow, or "#rrggbb"
  accent = "amber",
  -- colors = { night = { bg = "#0b0d12" } },               -- palette overrides
  -- on_highlights = function(hl, p) hl.Comment = { fg = p.teal, italic = true } end,

  -- language packs — browse them all with :Lumen packs (that picker remembers its own choices).
  -- Packs without extra plugins turn on right away, no restart needed.
  packs = { "lua", "json", "yaml", "toml", "markdown", "bash" },

  format_on_save = true,
  -- :Lumen update → "stable": plugin versions CI tested together with Lumen · "latest": newest
  update_channel = "stable",
  tabline = true, -- "auto" hides it for one file
  density = "balanced", -- compact | balanced | spacious
  icons = true, -- false for terminals without Nerd Fonts
  high_contrast = false, -- stronger comments, gutter and borders
  reduced_motion = false, -- turn off animated scrolling and transitions
  onboarding = true, -- offer the welcome menu on the first empty interactive launch
  suggest_project = true, -- suggest :Lumen setup once for a detected project
  winbar = true, -- breadcrumbs per window
  scrollbar = true, -- right-edge bar with diagnostic / git / search marks
  diagnostics = "text", -- "text" | "lines" | "signs"  (cycle live with <leader>uv)
  inlay_hints = true,
  smooth_scroll = true,
  -- keep the colorscheme and <leader>u toggles you pick across restarts (:Lumen forget resets them)
  remember = true,
  tmux_navigation = true,

  -- extra tasks for <leader>rt next to the auto-discovered ones (package.json, Makefile, cargo,
  -- .vscode/tasks.json…); <leader>rw re-runs the last task on every save
  -- tasks = { { name = "deploy", cmd = "./scripts/deploy.sh" } },
}
