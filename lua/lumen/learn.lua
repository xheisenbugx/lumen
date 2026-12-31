local M = {}
local api = vim.api
-- Examples precede practice. Lessons use disposable text and never need a server or network.
local lessons = {
  {
    "Motion",
    "w moves to the next word. Try w twice to land on three.",
    "one two three",
    function()
      return vim.fn.expand("<cword>") == "three"
    end,
  },
  { "Edit", "ciw replaces the current word. Type ciwlight then Escape.", "dark", "light" },
  {
    "Find",
    "/ searches this buffer. Type /amber and press Enter.",
    "red green amber",
    function()
      return vim.fn.expand("<cword>") == "amber"
    end,
  },
  { "Files", "Use <leader>ff and pick init.lua from the practice project.", "Choose a file", "init.lua" },
  { "Symbols", "Use <leader>ss to find calculate in this practice file.", "Choose a symbol", "calculate" },
  {
    "Debug",
    "In this simulation, set a breakpoint with <leader>db, continue with F5 and step with F10.",
    "print(6 * 7)",
    "Output   42",
  },
  { "Repeat", "ciw replaces a word. Use w and . to repeat that change on the next word.", "old old", "new new" },
  { "Rename", "Use <leader>cr to rename foo to bar. The exercise applies local LSP edits.", "foo + foo", "bar + bar" },
  { "Git", "Preview the sample hunk with <leader>ghp, then delete the added word with dw.", "extra stable", "stable" },
  {
    "Tests",
    "Run this sample with <leader>tr. Use $r4 to correct it, then run the test again.",
    "2 + 2 == 5",
    "2 + 2 == 4",
  },
  { "Settings", "Use :Lumen settings for preferences. In Lua, use ciw to replace false with true.", "false", "true" },
}
if api.nvim_mcursor then
  table.insert(lessons, {
    "Multicursor",
    "Use <leader>mw on cat to select matches. Change both to dog, then clear cursors.",
    "cat cat",
    "dog dog",
  })
end

function M.start()
  vim.cmd("botright new")
  local buf = api.nvim_get_current_buf()
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.wo.wrap = true
  local index = 1
  local mapped, complete = {}, true
  local function draw()
    for _, k in ipairs(mapped) do
      vim.keymap.del("n", k, { buffer = buf })
    end
    mapped, complete = {}, true
    local lesson = lessons[index]
    if not lesson then
      api.nvim_buf_set_lines(buf, 0, -1, false, { "Practice complete! Press q to return to your file." })
      return
    end
    local goal = type(lesson[4]) == "string" and "Goal   " .. lesson[4] or ""
    api.nvim_buf_set_lines(buf, 0, -1, false, {
      ("Lumen · %d/%d   %s"):format(index, #lessons, lesson[1]),
      lesson[2],
      goal,
      "",
      lesson[3],
      "",
      "Enter check    ] skip    [ previous    R retry    q close",
    })
    api.nvim_win_set_cursor(0, { 5, 0 })
    -- These buffer-local shortcuts simulate tools without touching a project.
    local function bind(lhs, fn)
      table.insert(mapped, lhs)
      vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, desc = "Practice " .. lesson[1] })
    end
    local function put(line, text)
      if api.nvim_buf_is_valid(buf) and lessons[index] == lesson and api.nvim_buf_line_count(buf) >= line then
        api.nvim_buf_set_lines(buf, line - 1, line, false, { text })
      end
    end
    if lesson[1] == "Files" or lesson[1] == "Symbols" then
      local files = lesson[1] == "Files"
      local choices = files and { "options.lua", "init.lua", "keys.lua" } or { "read", "calculate", "render" }
      bind(files and "<leader>ff" or "<leader>ss", function()
        vim.ui.select(choices, { prompt = "Practice · " .. lesson[1] }, function(choice)
          if choice then
            put(5, choice)
          end
        end)
      end)
    elseif lesson[1] == "Rename" then
      bind("<leader>cr", function()
        vim.ui.input({ prompt = "Rename foo to " }, function(name)
          if
            not name
            or not name:match("^[%a_][%w_]*$")
            or not api.nvim_buf_is_valid(buf)
            or lessons[index] ~= lesson
            or api.nvim_buf_get_lines(buf, 4, 5, false)[1] ~= lesson[3]
          then
            return
          end
          local edits = {}
          for _, col in ipairs({ 0, 6 }) do
            table.insert(edits, {
              newText = name,
              range = {
                start = { line = 4, character = col },
                ["end"] = { line = 4, character = col + 3 },
              },
            })
          end
          vim.lsp.util.apply_text_edits(edits, buf, "utf-8")
        end)
      end)
    elseif lesson[1] == "Debug" then
      local breakpoint, stopped = false, false
      bind("<leader>db", function()
        breakpoint, stopped = not breakpoint, false
        put(4, breakpoint and "● Breakpoint set" or "Breakpoint removed")
      end)
      bind("<F5>", function()
        stopped = breakpoint
        put(4, stopped and "Paused at print · F10 steps over" or "No breakpoint · use <leader>db first")
      end)
      bind("<F10>", function()
        if stopped then
          put(5, lesson[4])
        end
      end)
    elseif lesson[1] == "Git" then
      complete = false
      bind("<leader>ghp", function()
        complete = true
        put(4, "− stable")
      end)
    elseif lesson[1] == "Tests" then
      complete = false
      bind("<leader>tr", function()
        complete = api.nvim_buf_get_lines(buf, 4, 5, false)[1] == lesson[4]
        put(4, complete and "Passed" or "Failed · expected 4")
      end)
    end
  end
  local function map(key, fn)
    vim.keymap.set("n", key, fn, { buffer = buf, nowait = true })
  end
  map("q", "<cmd>close<cr>")
  map("R", draw)
  map("[", function()
    index = math.max(1, index - 1)
    draw()
  end)
  map("]", function()
    index = math.min(#lessons + 1, index + 1)
    draw()
  end)
  map("<CR>", function()
    if not lessons[index] then
      return vim.cmd.close()
    end
    local goal = lessons[index][4]
    local text = api.nvim_buf_get_lines(buf, 4, 5, false)[1]
    if (type(goal) == "function" and vim.fn.line(".") == 5 and goal()) or (complete and text == goal) then
      index = index + 1
      draw()
    else
      Lumen.notify("Try again on line 5, or press R to reset.")
    end
  end)
  draw()
  return buf
end

function M.welcome()
  local items = {
    { "Choose colors and editor settings", "settings" },
    { "Five essential shortcuts", "shortcuts" },
    { "Check tools and dependencies", "health" },
    { "Preview project setup", "setup" },
    { "Select language packs", "packs" },
    { "Learn editing in a scratch buffer", "learn" },
    { "Search actions and shortcuts", "actions" },
    { "Open a project", "open" },
    { "Open your configuration", "config" },
    { "Skip for now", "close" },
  }
  vim.ui.select(items, {
    prompt = "Welcome to Lumen",
    format_item = function(item)
      return item[1]
    end,
  }, function(item)
    if item then
      vim.schedule(function()
        if item[2] == "close" then
          return
        end
        if item[2] == "open" then
          return require("lumen.workspace").run({ "open" })
        end
        if item[2] == "shortcuts" then
          local leader = vim.g.mapleader == " " and "Space" or (vim.g.mapleader or "\\")
          return vim.ui.select(
            { "ff   Find files", "sg   Search text", "p    Actions", "cw   Explain this buffer", "L    Lumen menu" },
            { prompt = "Press " .. leader .. " then the keys below. Select to try." },
            function(key)
              if key then
                vim.api.nvim_feedkeys(vim.keycode("<leader>" .. key:match("^%S+")), "m", false)
              end
            end
          )
        end
        vim.cmd("Lumen " .. item[2])
      end)
    end
  end)
end
return M
