-- One interactive headless session in the benchmark sandbox. These are
-- measurements, not deadlines. Only the setup and correctness checks gate CI.
local api, clock = vim.api, vim.uv.hrtime
local function measure(label, n, fn)
  local times = {}
  for i = 1, n do
    local start = clock()
    fn(i)
    times[i] = (clock() - start) / 1e6
  end
  table.sort(times)
  io.stdout:write(("%s %.3f ms (median of %d)\n"):format(label, times[math.ceil(n / 2)], n))
end

local function exercise()
  local root = vim.fn.tempname()
  vim.fn.mkdir(root, "p")
  root = assert(vim.uv.fs_realpath(root))
  vim.fn.writefile({ "{}" }, root .. "/package.json")
  local path = root .. "/example.txt"
  vim.fn.writefile({ "example" }, path)
  measure("Second project, edit and detect", 1, function()
    vim.cmd.edit(vim.fn.fnameescape(path))
    assert(Lumen.project().package_root == root)
  end)
  local lines, diagnostics = {}, {}
  for i = 1, 20000 do
    lines[i] = "sample text for scrolling"
    if i <= 3000 then
      diagnostics[i] = { lnum = i * 6, col = 0, message = "benchmark" }
    end
  end
  api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.diagnostic.set(api.nvim_create_namespace("bench"), 0, diagnostics)
  local scrollbar = require("lumen.ui.scrollbar")
  scrollbar.refresh()
  measure("Insert one character and redraw with 3k diagnostics", 100, function()
    vim.cmd.normal({ "ix", bang = true })
    vim.cmd.redraw()
  end)
  measure("Search and first scrollbar chunk on 20k lines", 20, function(i)
    local pattern = i % 2 == 1 and "sample" or "text"
    vim.fn.setreg("/", pattern)
    vim.v.hlsearch = 1
    assert(vim.fn.search(pattern, "w") > 0)
    scrollbar.refresh()
  end)
  vim.cmd.nohlsearch()
  scrollbar.refresh()
  local buffers = {}
  for i = 1, 125 do
    local buf = api.nvim_create_buf(true, false)
    api.nvim_buf_set_name(buf, root .. "/" .. i .. ".txt")
    buffers[i] = buf
  end
  local tabline = require("lumen.ui.tabline")
  local function switch(i)
    api.nvim_set_current_buf(buffers[(i - 1) % #buffers + 1])
    tabline.render()
  end
  for i = 1, #buffers do
    switch(i)
  end
  local function heap()
    vim.wait(100)
    collectgarbage("collect")
    return collectgarbage("count") / 1024
  end
  local before = heap()
  measure("Switch and render among 125 buffers", 1000, switch)
  io.stdout:write(("Lua heap change after 1000 switches %+.2f MiB\n"):format(heap() - before))
  assert(vim.v.errmsg == "", vim.v.errmsg)
end

local function checked(fn)
  return function()
    local ok, err = xpcall(fn, debug.traceback)
    if not ok then
      io.stderr:write(err .. "\n")
      vim.cmd("cquit 1")
    end
  end
end
api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = vim.schedule_wrap(checked(function()
    local first = vim.fn.tempname()
    vim.fn.mkdir(first, "p")
    vim.fn.writefile({ "{}" }, first .. "/package.json")
    vim.cmd.edit(vim.fn.fnameescape(first .. "/example.txt"))
    assert(Lumen.project().package_root == vim.uv.fs_realpath(first))
    local buf = api.nvim_get_current_buf()
    api.nvim_buf_set_lines(buf, 0, -1, false, { "lumenCompletionProbe", "" })
    api.nvim_win_set_cursor(0, { 2, 0 })
    local start = clock()
    api.nvim_input("ilumenComp")
    local requested = false
    local function poll()
      local cmp = package.loaded["blink.cmp"]
      if not requested and package.loaded["blink.cmp.completion"] and api.nvim_get_current_line() == "lumenComp" then
        requested = true
        cmp.show({ providers = { "buffer" } })
      end
      for _, item in ipairs(cmp and cmp.get_items() or {}) do
        if item.label == "lumenCompletionProbe" then
          io.stdout:write(("First insert to buffer completion %.1f ms\n"):format((clock() - start) / 1e6))
          api.nvim_create_autocmd("InsertLeave", {
            once = true,
            callback = vim.schedule_wrap(checked(function()
              vim.cmd("enew!")
              exercise()
              vim.cmd("qa!")
            end)),
          })
          api.nvim_input("<Esc>")
          return
        end
      end
      assert(clock() - start < 5e9, "No buffer completion. Check :checkhealth blink.cmp")
      vim.defer_fn(checked(poll), 1)
    end
    vim.defer_fn(checked(poll), 1)
  end)),
})
