-- Test adapters are picked from your other enabled packs.
local enabled = require("lumen.packs").enabled()
local function run(strategy)
  vim.g.lumen_last_test = vim.api.nvim_buf_get_name(0)
  vim.g.lumen_last_test_line = vim.fn.line(".")
  if strategy == "dap" and not Lumen.has("nvim-dap") then
    return Lumen.warn("Enable the dap pack to debug tests")
  end
  require("neotest").run.run({ strategy = strategy })
end

local by_pack = {
  python = { { "nvim-neotest/neotest-python" }, "neotest-python" },
  typescript = {
    { "nvim-neotest/neotest-jest", "marilari88/neotest-vitest" },
    "neotest-jest",
    "neotest-vitest",
  },
  go = { { "fredrikaverpil/neotest-golang" }, "neotest-golang" },
  rust = { { "rouge8/neotest-rust" }, "neotest-rust" },
}
local deps, adapters = { "nvim-neotest/nvim-nio", "nvim-lua/plenary.nvim" }, {}
for pack, spec in pairs(by_pack) do
  if enabled[pack] then
    vim.list_extend(deps, spec[1])
    vim.list_extend(adapters, vim.list_slice(spec, 2))
  end
end

---@type lumen.Pack
return {
  desc = "Testing (neotest, adapters for your enabled languages)",
  ft = {},
  plugins = {
    {
      "nvim-neotest/neotest",
      dependencies = deps,
      opts = { status = { virtual_text = true }, diagnostic = { enabled = true }, output = { open_on_run = true } },
      config = function(_, opts)
        opts.adapters = {}
        for _, name in ipairs(adapters) do
          local ok, adapter = pcall(require, name)
          if ok then
            if name == "neotest-golang" then
              adapter = adapter({})
            end
            if name == "neotest-rust" then
              adapter = require("lumen.tasks.rust")(adapter)
            end
            opts.adapters[#opts.adapters + 1] = adapter
          end
        end
        require("neotest").setup(opts)
      end,
      -- stylua: ignore
      keys = {
        { "<leader>tt", function() vim.g.lumen_last_test_line=nil; vim.g.lumen_last_test=vim.api.nvim_buf_get_name(0); require("neotest").run.run(vim.g.lumen_last_test) end, desc = "Run file" },
        { "<leader>tT", function() require("neotest").run.run(vim.uv.cwd()) end, desc = "Run all files" },
        { "<leader>tr", function() run() end, desc = "Run nearest" },
        { "<leader>tL", function()
          if vim.g.lumen_last_test then require("neotest").run.run(vim.g.lumen_last_test)
          else Lumen.warn("No previous test file") end
        end, desc = "Run previous test file" },
        { "<leader>tR", function()
          local file=vim.g.lumen_last_test
          if not file or vim.fn.filereadable(file)==0 then return Lumen.warn("No saved test") end
          if not vim.g.lumen_last_test_line then return require("neotest").run.run(file) end
          vim.cmd.edit(vim.fn.fnameescape(file))
          vim.api.nvim_win_set_cursor(0,{math.min(vim.fn.line("$"),vim.g.lumen_last_test_line),0})
          run()
        end, desc="Resume saved test" },
        { "<leader>tl", function() require("neotest").run.run_last() end, desc = "Run last" },
        { "<leader>td", function() run("dap") end, desc = "Debug nearest" },
        { "<leader>ts", function() require("neotest").summary.toggle() end, desc = "Summary" },
        { "<leader>to", function() require("neotest").output.open({ enter = true, auto_close = true }) end, desc = "Output" },
        { "<leader>tO", function() require("neotest").output_panel.toggle() end, desc = "Output panel" },
        { "<leader>tS", function() require("neotest").run.stop() end, desc = "Stop" },
        { "<leader>tw", function() require("neotest").watch.toggle(vim.fn.expand("%")) end, desc = "Watch file" },
        { "]T", function() require("neotest").jump.next({ status = "failed" }) end, desc = "Next failed test" },
        { "[T", function() require("neotest").jump.prev({ status = "failed" }) end, desc = "Prev failed test" },
      },
    },
    { "folke/which-key.nvim", opts = { spec = { { "<leader>t", group = "test", icon = "󰙨 " } } } },
  },
}
