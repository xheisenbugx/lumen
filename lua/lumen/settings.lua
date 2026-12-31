-- A separate, data-only layer between handwritten config and project overrides.
local M = { path = vim.fn.stdpath("state") .. "/lumen/settings.json" }
local api = vim.api
local state = require("lumen.state")
local toggle = { true, false }
local schema = {
  { "colorscheme", { "lumen", "lumen-night", "lumen-dawn", "catppuccin-mocha", "catppuccin-latte" }, "Color scheme" },
  {
    "accent",
    { "amber", "orange", "red", "rose", "violet", "blue", "sky", "cyan", "teal", "green", "yellow" },
    "Focus color",
  },
  { "high_contrast", toggle, "Brighter comments and borders" },
  { "transparent", toggle, "Use the terminal background" },
  { "italics", toggle, "Italic comments and keywords" },
  { "density", { "compact", "balanced", "spacious" }, "Interface spacing" },
  { "icons", toggle, "Nerd Font glyphs" },
  { "reduced_motion", toggle, "Avoid animated transitions" },
  { "tabline", { "auto", true, false }, "Buffer tabs" },
  { "winbar", toggle, "Symbol breadcrumbs" },
  { "scrollbar", toggle, "Overview of marks" },
  { "statusline", toggle, "Global status line" },
  { "format_on_save", toggle, "Format when writing" },
  { "diagnostics", { "text", "lines", "signs" }, "Diagnostic display" },
  { "inlay_hints", toggle, "LSP inlay hints" },
  { "smooth_scroll", toggle, "Animate scrolling" },
  { "onboarding", toggle, "First-launch welcome menu" },
  { "suggest_project", toggle, "Recommend project setup" },
  { "suggest_packs", toggle, "Recommend language packs" },
  { "auto_install_parsers", toggle, "Install parsers on demand" },
  { "remember", toggle, "Keep UI choices" },
  { "tmux_navigation", toggle, "Cross tmux panes" },
  { "ui2", toggle, "Native message UI" },
  { "update_channel", { "stable", "latest" }, "Plugin update policy" },
}
M.schema = schema

function M.validate(data)
  local clean = {}
  for _, field in ipairs(schema) do
    local key = field[1]
    if vim.tbl_contains(field[2], data[key]) then
      clean[key] = data[key]
    end
  end
  return clean
end
function M.read(path)
  return M.validate(state.read(path or M.path))
end

local function display(value)
  if type(value) == "boolean" then
    return value and "on" or "off"
  end
  return tostring(value)
end

function M.open(focus)
  local config = require("lumen.config")
  local remember = require("lumen.remember")
  local saved = M.read()
  local edited, base, reset = {}, {}, {}
  local scheme, background = vim.g.colors_name, vim.o.background
  local buf = api.nvim_create_buf(false, true)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = math.min(86, vim.o.columns - 4),
    height = math.min(#schema, vim.o.lines - 6),
    row = 1,
    col = math.max(0, math.floor((vim.o.columns - 88) / 2)),
    border = "rounded",
    style = "minimal",
    title = " Lumen settings ",
    title_pos = "center",
    footer = " h/l change · r inherit · d default · / search · Enter save · q cancel ",
  })
  vim.bo[buf].bufhidden = "wipe"
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false
  local function draw()
    local lines = {}
    for _, field in ipairs(schema) do
      local key = field[1]
      local value = edited[key]
      if value == nil then
        value = saved[key]
      end
      if value == nil then
        value = config[key]
      end
      local source = config.source(key)
      if reset[key] then
        source = "inherit on restart"
      elseif edited[key] ~= nil then
        source = "pending"
      elseif saved[key] ~= nil and source ~= "managed settings" then
        source = "overridden by " .. source
      end
      lines[#lines + 1] = ("%s %-21s %-18s %s · %s"):format(
        (edited[key] ~= nil or reset[key]) and "*" or " ",
        key,
        reset[key] and "inherit" or display(value),
        field[3],
        source
      )
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
  end
  local function change(step)
    local index = api.nvim_win_get_cursor(win)[1]
    local key, choices = unpack(schema[index])
    if step == "default" then
      edited[key], reset[key] = config.defaults[key], nil
    elseif step == 0 then
      edited[key], reset[key] = nil, true
    else
      local value = edited[key]
      if value == nil then
        value = saved[key]
      end
      if value == nil then
        value = config[key]
      end
      local i = vim.fn.index(choices, value)
      edited[key] = choices[(i + step) % #choices + 1]
      reset[key] = nil
    end
    if index <= 5 then
      remember.preview = true
      if base[key] == nil then
        base[key] = config[key]
      end
      config[key] = edited[key]
      if config[key] == nil then
        config[key] = base[key]
      end
      local ok, err = pcall(vim.cmd.colorscheme, edited.colorscheme or scheme)
      if not ok then
        Lumen.warn(err)
      end
    end
    draw()
  end
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if next(base) then
        for k, v in pairs(base) do
          config[k] = v
        end
        vim.schedule(function()
          vim.o.background = background
          pcall(vim.cmd.colorscheme, scheme)
          vim.schedule(function()
            remember.preview = false
          end)
        end)
      end
    end,
  })
  local function map(key, fn)
    vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true })
  end
  map("h", function()
    change(-1)
  end)
  map("l", function()
    change(1)
  end)
  map("r", function()
    change(0)
  end)
  local function close()
    api.nvim_win_close(win, true)
  end
  map("d", function()
    change("default")
  end)
  map("q", close)
  map("<Esc>", close)
  map("<CR>", function()
    if not next(edited) and not next(reset) then
      return close()
    end
    if
      state.change(M.path, function(current)
        for k in pairs(reset) do
          current[k] = nil
        end
        return M.validate(vim.tbl_extend("force", current, edited))
      end)
    then
      close()
      vim.schedule(function()
        require("lumen.packs").prompt_restart("Settings saved")
      end)
    end
  end)
  draw()
  for i, field in ipairs(schema) do
    if field[1] == focus then
      api.nvim_win_set_cursor(win, { i, 0 })
      break
    end
  end
  return buf
end

return M
