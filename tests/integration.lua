-- Real adapters, an isolated checkout, and a local breakpoint. No project Lua.
local api = vim.api
local function run()
  require("lumen.config").remember = false
  vim.ui.select = function(_, _, cb)
    cb(nil)
  end
  vim.ui.input = function(_, cb)
    cb(nil)
  end
  local dir = vim.fn.stdpath("cache") .. "/lumen-fixture"
  vim.fn.mkdir(dir .. "/src", "p")
  vim.fn.mkdir(dir .. "/.vscode", "p")
  dir = assert(vim.uv.fs_realpath(dir))
  local function write(name, lines)
    vim.fn.writefile(lines, dir .. "/" .. name)
  end
  write("package.json", { '{"name":"lumen-fixture","private":true}' })
  write("package-lock.json", { "{}" })
  write("tsconfig.json", { "{}" })
  write("pyproject.toml", { "[tool.pytest.ini_options]", "testpaths = ['.']" })
  write("go.mod", { "module example.org/lumen", "go 1.22" })
  write("Cargo.toml", { "[package]", 'name = "fixture"', 'version = "0.1.0"', 'edition = "2021"' })
  write(".vscode/launch.json", {
    vim.json.encode({
      configurations = {
        {
          name = "Run fixture",
          type = "python",
          request = "launch",
          program = dir .. "/debug.py",
          cwd = dir,
          console = "internalConsole",
        },
      },
    }),
  })
  write("debug.py", { "value = 21", "print(value * 2)" })
  write("test_demo.py", { "from demo import answer", "def test_answer():", "    assert answer == 42" })
  local function open(name)
    vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name))
  end
  for _, case in ipairs({
    { "demo.ts", "export const answer = 42", "typescript", "vtsls" },
    { "Demo.vue", "<template><div>42</div></template>", "vue", "vue_ls", "vtsls" },
    { "main.go", "package main", "go", "gopls" },
    { "src/main.rs", "fn main() {}", "rust", "rust_analyzer" },
    { "demo.py", "answer = 42", "python", "basedpyright" },
  }) do
    write(case[1], { case[2] })
    open(case[1])
    local buf = api.nvim_get_current_buf()
    assert(vim.bo.filetype == case[3], case[1] .. " detected as " .. vim.bo.filetype)
    for _, name in ipairs(vim.list_slice(case, 4)) do
      assert(
        vim.wait(45000, function()
          local client = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
          return client and client.initialized and client.root_dir == dir
        end, 50),
        "Missing " .. name .. " in " .. case[1] .. " at " .. dir
      )
    end
    assert(vim.treesitter.highlighter.active[buf], "Missing highlighting for " .. case[1])
    print("Ready", case[1])
  end
  vim.cmd.cd(vim.fn.fnameescape(dir))
  open("test_demo.py")
  local test = require("neotest")
  local testbuf = api.nvim_get_current_buf()
  local function result(status)
    return vim.wait(30000, function()
      for _, id in ipairs(test.state.adapter_ids()) do
        local counts = test.state.status_counts(id)
        if id:find("neotest-python", 1, true) and counts and counts[status] == 1 then
          return true
        end
      end
    end, 100)
  end
  assert(
    vim.wait(10000, function()
      return #vim.lsp.get_clients({ bufnr = testbuf, name = "basedpyright" }) > 0
    end),
    "Python test did not attach"
  )
  api.nvim_feedkeys(vim.keycode("<leader>tw"), "mx", false)
  assert(result("passed"), "pytest did not pass on watch startup")
  print("pytest passed")
  local function change(value)
    open("demo.py")
    api.nvim_buf_set_lines(0, 0, -1, false, { "answer = " .. value })
    vim.cmd("silent write")
  end
  change("1")
  assert(result("failed"), "watch did not detect the changed dependency")
  assert(
    vim.wait(5000, function()
      for _, d in ipairs(vim.diagnostic.get(testbuf)) do
        if d.source == "neotest" then
          return true
        end
      end
    end),
    "missing inline test failure"
  )
  change("42")
  assert(result("passed"), "watch did not detect the repair")
  test.watch.stop()
  print("pytest watch reported the dependency failure and recovered")
  vim.cmd.cd(vim.fn.stdpath("cache"))
  open("debug.py")
  local dap = require("dap")
  local config = dap.providers.configs["dap.launch.json"](api.nvim_get_current_buf())[1]
  assert(config and config.name == "Run fixture", "Missing debug configuration")
  dap.adapters.python = { type = "executable", command = vim.fn.exepath("python"), args = { "-m", "debugpy.adapter" } }
  local stopped, finished = false, false
  dap.listeners.after.event_stopped.fixture = function(_, body)
    stopped = body.reason == "breakpoint"
  end
  dap.listeners.after.event_terminated.fixture = function()
    finished = true
  end
  api.nvim_win_set_cursor(0, { 2, 0 })
  dap.toggle_breakpoint()
  dap.run(config)
  assert(
    vim.wait(30000, function()
      return stopped and dap.session() and dap.session().current_frame and dap.session().current_frame.line == 2
    end, 50),
    "debugpy missed breakpoint"
  )
  dap.continue()
  assert(
    vim.wait(10000, function()
      return finished
    end, 50),
    "debugpy did not terminate"
  )
  assert(vim.v.errmsg == "", vim.v.errmsg)
  print("debugpy hit breakpoint and exited")
end
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    vim.schedule(function()
      local ok, err = xpcall(run, debug.traceback)
      if not ok then
        print(err)
        vim.cmd("cquit 1")
      end
      vim.cmd("qa!")
    end)
  end,
})
