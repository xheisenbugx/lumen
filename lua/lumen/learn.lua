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
  { "Repeat", "ciw replaces a word. Use w and . to repeat that change on the next word.", "old old", "new new" },
  {
    "Rename",
    "Use <leader>cr for LSP rename. Here practice a local change with :s/foo/bar/g",
    "foo + foo",
    "bar + bar",
  },
  {
    "Git",
    "Use ]h to reach a hunk and <leader>ghp to preview it. Practice deleting an extra word with dw.",
    "extra stable",
    "stable",
  },
  {
    "Tests",
    "<leader>tr runs the nearest test and <leader>td debugs it. Here use $r4 to fix the expected result.",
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
  local function draw()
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
    if (type(goal) == "function" and vim.fn.line(".") == 5 and goal()) or text == goal then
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
    { "Check tools and dependencies", "health" },
    { "Preview project setup", "setup" },
    { "Select language packs", "packs" },
    { "Learn editing in a scratch buffer", "learn" },
    { "Search actions and shortcuts", "actions" },
    { "Open your configuration", "config" },
  }
  vim.ui.select(items, {
    prompt = "Welcome to Lumen",
    format_item = function(item)
      return item[1]
    end,
  }, function(item)
    if item then
      vim.schedule(function()
        vim.cmd("Lumen " .. item[2])
      end)
    end
  end)
end
return M
