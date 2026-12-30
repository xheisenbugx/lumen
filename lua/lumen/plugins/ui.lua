local config = require("lumen.config")
local function glyph(s)
  return config.icons and s or ""
end

-- the yazi pack takes over the explorer: <leader>e / E open yazi (packs/yazi.lua), not Snacks.explorer
local yazi = require("lumen.packs").enabled().yazi == true

local logo = {
  "██╗     ██╗   ██╗███╗   ███╗███████╗███╗   ██╗",
  "██║     ██║   ██║████╗ ████║██╔════╝████╗  ██║",
  "██║     ██║   ██║██╔████╔██║█████╗  ██╔██╗ ██║",
  "██║     ██║   ██║██║╚██╔╝██║██╔══╝  ██║╚██╗██║",
  "███████╗╚██████╔╝██║ ╚═╝ ██║███████╗██║ ╚████║",
  "╚══════╝ ╚═════╝ ╚═╝     ╚═╝╚══════╝╚═╝  ╚═══╝",
}

local function dashboard_sections()
  local sections = { { padding = 1 } }
  for i, line in ipairs(logo) do
    sections[#sections + 1] = { text = { { line, hl = "LumenLogo" .. i } }, align = "center" }
  end
  sections[#sections + 1] = {
    text = { { "light, fast & beautiful", hl = "LumenTagline" } },
    align = "center",
    padding = 2,
  }
  vim.list_extend(sections, {
    { section = "keys", gap = (config.density == "compact" or vim.o.lines < 44) and 0 or 1, padding = 2 },
    {
      icon = glyph(" "),
      title = "Recent",
      section = "recent_files",
      cwd = true,
      limit = 5,
      indent = 2,
      padding = 2,
    },
    { section = "startup" },
  })
  return sections
end

return {
  -- icons, also served to plugins expecting nvim-web-devicons
  {
    "nvim-mini/mini.icons",
    lazy = true,
    opts = { style = config.icons and "glyph" or "ascii" },
    init = function()
      package.preload["nvim-web-devicons"] = function()
        require("mini.icons").mock_nvim_web_devicons()
        return package.loaded["nvim-web-devicons"]
      end
    end,
  },

  {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    ---@type snacks.Config
    opts = {
      bigfile = { enabled = true },
      quickfile = { enabled = true },
      input = { enabled = true },
      notifier = { enabled = true, timeout = 2500, style = "compact", top_down = false },
      scope = { enabled = true },
      words = { enabled = true, debounce = 120 },
      animate = { enabled = not config.reduced_motion },
      scroll = {
        enabled = config.smooth_scroll and not config.reduced_motion,
        animate = { duration = { step = 10, total = 160 } },
      },
      statuscolumn = { enabled = true, folds = { open = false, git_hl = true } },
      indent = {
        enabled = true,
        indent = { char = "▏" },
        scope = { char = "▏", hl = "SnacksIndentScope" },
        animate = { enabled = false },
        filter = function(buf)
          return vim.bo[buf].buftype == "" and vim.g.snacks_indent ~= false and vim.b[buf].snacks_indent ~= false
        end,
      },
      explorer = { enabled = not yazi, replace_netrw = not yazi },
      picker = {
        enabled = true,
        ui_select = true,
        prompt = config.icons and " " or "> ",
        layout = { cycle = true },
        matcher = { frecency = true },
        formatters = { file = { filename_first = true } },
        win = {
          input = {
            keys = {
              ["<a-c>"] = { "toggle_cwd", mode = { "n", "i" } },
            },
          },
        },
        actions = {
          toggle_cwd = function(p)
            local root = Lumen.root()
            local cwd = vim.fs.normalize(vim.uv.cwd() or ".")
            local current = p:cwd()
            p:set_cwd(current == root and cwd or root)
            p:find()
          end,
        },
        sources = {
          explorer = { layout = { layout = { position = "left", width = 34 } } },
        },
      },
      dashboard = {
        enabled = true,
        width = 56,
        preset = {
          keys = {
            { icon = glyph("?"), key = "?", desc = "Welcome & learn", action = ":Lumen welcome" },
            { icon = glyph(" "), key = "f", desc = "Find file", action = ":lua Snacks.dashboard.pick('files')" },
            { icon = glyph(" "), key = "g", desc = "Find text", action = ":lua Snacks.dashboard.pick('live_grep')" },
            {
              icon = glyph(" "),
              key = "r",
              desc = "Recent files",
              action = ":lua Snacks.dashboard.pick('oldfiles')",
            },
            { icon = glyph(" "), key = "p", desc = "Projects", action = ":lua Snacks.picker.projects()" },
            { icon = glyph(" "), key = "n", desc = "New file", action = ":ene | startinsert" },
            { icon = glyph(" "), key = "s", desc = "Restore session", section = "session" },
            { icon = glyph("󰗊 "), key = "P", desc = "Language packs", action = ":Lumen packs" },
            { icon = glyph(" "), key = "c", desc = "Config", action = ":Lumen config" },
            { icon = glyph("󰒲 "), key = "l", desc = "Plugins", action = ":Lazy" },
            { icon = glyph(" "), key = "q", desc = "Quit", action = ":qa" },
          },
        },
        sections = dashboard_sections(),
      },
      styles = {
        notification = { wo = { wrap = true } },
        input = { relative = "cursor", row = -3, col = 0, width = 50 },
        lazygit = { width = 0.92, height = 0.9 },
        terminal = { wo = { winbar = "" } },
      },
    },
    -- stylua: ignore
    keys = {
      -- top level
      { "<leader><space>", function() Snacks.picker.smart({ cwd = Lumen.root() }) end, desc = "Find files (smart)" },
      { "<leader>/", function() Snacks.picker.grep({ cwd = Lumen.root() }) end, desc = "Grep (root)" },
      { "<leader>,", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>:", function() Snacks.picker.command_history() end, desc = "Command history" },
      { "<leader>n", function() Snacks.notifier.show_history() end, desc = "Notification history" },
      { "<leader>.", function() Snacks.scratch() end, desc = "Scratch buffer" },
      { "<leader>S", function() Snacks.scratch.select() end, desc = "Select scratch" },
      -- find
      { "<leader>ff", function() Snacks.picker.files({ cwd = Lumen.root() }) end, desc = "Files (root)" },
      { "<leader>fF", function() Snacks.picker.files() end, desc = "Files (cwd)" },
      { "<leader>fg", function() Snacks.picker.git_files() end, desc = "Git files" },
      { "<leader>fr", function() Snacks.picker.recent() end, desc = "Recent" },
      { "<leader>fR", function() Snacks.picker.recent({ filter = { cwd = true } }) end, desc = "Recent (cwd)" },
      { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
      { "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, desc = "Config files" },
      { "<leader>fp", function() Snacks.picker.projects() end, desc = "Projects" },
      -- search
      { "<leader>sg", function() Snacks.picker.grep({ cwd = Lumen.root() }) end, desc = "Grep (root)" },
      { "<leader>sG", function() Snacks.picker.grep() end, desc = "Grep (cwd)" },
      { "<leader>sw", function() Snacks.picker.grep_word({ cwd = Lumen.root() }) end, desc = "Word / selection", mode = { "n", "x" } },
      { "<leader>sb", function() Snacks.picker.lines() end, desc = "Buffer lines" },
      { "<leader>sB", function() Snacks.picker.grep_buffers() end, desc = "Grep open buffers" },
      { "<leader>s\"", function() Snacks.picker.registers() end, desc = "Registers" },
      { "<leader>s/", function() Snacks.picker.search_history() end, desc = "Search history" },
      { "<leader>sa", function() Snacks.picker.autocmds() end, desc = "Autocmds" },
      { "<leader>sc", function() Snacks.picker.command_history() end, desc = "Command history" },
      { "<leader>sC", function() Snacks.picker.commands() end, desc = "Commands" },
      { "<leader>sd", function() Snacks.picker.diagnostics() end, desc = "Diagnostics" },
      { "<leader>sD", function() Snacks.picker.diagnostics_buffer() end, desc = "Buffer diagnostics" },
      { "<leader>sh", function() Snacks.picker.help() end, desc = "Help pages" },
      { "<leader>sH", function() Snacks.picker.highlights() end, desc = "Highlights" },
      { "<leader>si", function() Snacks.picker.icons() end, desc = "Icons" },
      { "<leader>sj", function() Snacks.picker.jumps() end, desc = "Jumps" },
      { "<leader>sk", function() Snacks.picker.keymaps() end, desc = "Keymaps" },
      { "<leader>sl", function() Snacks.picker.loclist() end, desc = "Location list" },
      { "<leader>sm", function() Snacks.picker.marks() end, desc = "Marks" },
      { "<leader>sM", function() Snacks.picker.man() end, desc = "Man pages" },
      { "<leader>sp", function() Snacks.picker.lazy() end, desc = "Plugin specs" },
      { "<leader>sq", function() Snacks.picker.qflist() end, desc = "Quickfix list" },
      { "<leader>sR", function() Snacks.picker.resume() end, desc = "Resume last picker" },
      { "<leader>su", function() Snacks.picker.undo() end, desc = "Undo history" },
      -- git
      { "<leader>gg", function()
        -- without lazygit, Snacks throws a raw "not executable" Lua error
        if vim.fn.executable("lazygit") == 0 then
          return Lumen.warn("lazygit isn't installed: https://github.com/jesseduffield/lazygit#installation")
        end
        Snacks.lazygit({ cwd = Lumen.root.git() })
      end, desc = "Lazygit" },
      { "<leader>gs", function() Snacks.picker.git_status() end, desc = "Status" },
      { "<leader>gS", function() Snacks.picker.git_stash() end, desc = "Stash" },
      { "<leader>gl", function() Snacks.picker.git_log({ cwd = Lumen.root.git() }) end, desc = "Log" },
      { "<leader>gf", function() Snacks.picker.git_log_file() end, desc = "File history" },
      { "<leader>gL", function() Snacks.picker.git_log_line() end, desc = "Line history" },
      { "<leader>gd", function() Snacks.picker.git_diff() end, desc = "Diff (hunks)" },
      { "<leader>gb", function() Snacks.picker.git_branches() end, desc = "Branches" },
      { "<leader>gB", function() Snacks.gitbrowse() end, desc = "Open in browser", mode = { "n", "x" } },
      -- lsp-ish
      { "<leader>ss", function() Snacks.picker.lsp_symbols() end, desc = "Symbols" },
      { "<leader>sS", function() Snacks.picker.lsp_workspace_symbols() end, desc = "Workspace symbols" },
      { "<leader>cR", function() Snacks.rename.rename_file() end, desc = "Rename file" },
      -- normal mode only: in terminal mode they swallowed `[[`/`]]` typed into shells and made every
      -- `[`/`]` wait for 'timeoutlen' (lazygit tabs)
      { "]]", function() Snacks.words.jump(vim.v.count1) end, desc = "Next reference" },
      { "[[", function() Snacks.words.jump(-vim.v.count1) end, desc = "Prev reference" },
      { "<leader>un", function() Snacks.notifier.hide() end, desc = "Dismiss notifications" },
    },
  },

  {
    "folke/snacks.nvim",
    -- stylua: ignore
    keys = yazi and {} or {
      { "<leader>e", function() Snacks.explorer({ cwd = Lumen.root() }) end, desc = "Explorer (root)" },
      { "<leader>E", function() Snacks.explorer() end, desc = "Explorer (cwd)" },
    },
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts_extend = { "spec" },
    opts = {
      preset = "helix",
      delay = 250,
      win = { border = "rounded", padding = { 1, 2 }, title = true, title_pos = "center" },
      icons = { rules = false, separator = "" },
      spec = {
        {
          mode = { "n", "x" },
          { "<leader><tab>", group = "tabs", icon = glyph("󰓩 ") },
          {
            "<leader>b",
            group = "buffer",
            icon = glyph("󰈔 "),
            expand = function()
              return require("which-key.extras").expand.buf()
            end,
          },
          { "<leader>c", group = "code", icon = glyph(" ") },
          { "<leader>d", group = "debug", icon = glyph(" ") },
          { "<leader>f", group = "find", icon = glyph(" ") },
          { "<leader>g", group = "git", icon = glyph(" ") },
          { "<leader>gh", group = "hunks", icon = glyph(" ") },
          { "<leader>m", group = "multicursor", icon = glyph("󰭊 ") },
          { "<leader>q", group = "quit / session", icon = glyph("󰗼 ") },
          { "<leader>r", group = "run / tasks", icon = glyph(" ") },
          { "<leader>s", group = "search", icon = glyph(" ") },
          { "<leader>u", group = "toggle", icon = glyph(" ") },
          {
            "<leader>w",
            group = "windows",
            proxy = "<c-w>",
            expand = function()
              return require("which-key.extras").expand.win()
            end,
          },
          { "<leader>x", group = "diagnostics", icon = glyph("󱖫 ") },
          { "[", group = "prev" },
          { "]", group = "next" },
          { "g", group = "goto" },
          { "gs", group = "surround" },
          { "z", group = "fold" },
        },
        {
          cond = vim.api.nvim_mcursor ~= nil,
          { "Q", desc = "Toggle multicursor", mode = { "n", "x" } },
          { "gQ", desc = "Restore multicursors" },
          { "q=", desc = "Multicursor follow mode" },
          { "]C", desc = "Next cursor" },
          { "[C", desc = "Prev cursor" },
        },
      },
    },
    keys = {
      {
        "<leader>?",
        function()
          -- when this key is what loads which-key, its setup finishes on the next tick
          -- (vim.schedule): showing right away indexes config it hasn't built yet
          vim.schedule(function()
            require("which-key").show({ global = false })
          end)
        end,
        desc = "Buffer keymaps",
      },
    },
  },
}
