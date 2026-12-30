---@type lumen.Pack
return {
  desc = "Python (basedpyright, ruff)",
  ft = { "python" },
  requires = { { "python3", "python" } },
  parsers = { "python", "rst", "ninja" },
  servers = {
    basedpyright = {
      -- Only point the server at project-owned executables for a trusted project.
      before_init = function(_, cfg)
        local project = require("lumen.project")
        if not project.trusted or type(cfg.root_dir) ~= "string" then
          return
        end
        local python = cfg.settings.python or {}
        if python.pythonPath or python.venvPath then
          return
        end
        local root = project.root()
        local dir = cfg.root_dir
        while root and (dir == root or vim.startswith(dir, root .. "/")) do
          local exe = dir .. "/.venv/" .. (vim.fn.has("win32") == 1 and "Scripts/python.exe" or "bin/python")
          if vim.uv.fs_stat(dir .. "/.venv/pyvenv.cfg") and vim.fn.executable(exe) == 1 then
            python.pythonPath = exe
            cfg.settings.python = python
            return
          end
          if dir == root then
            break
          end
          dir = vim.fs.dirname(dir)
        end
      end,
      settings = {
        basedpyright = { analysis = { typeCheckingMode = "standard", autoImportCompletions = true } },
      },
    },
    ruff = {
      -- let basedpyright own hover
      on_attach = function(client)
        client.server_capabilities.hoverProvider = false
      end,
    },
  },
  formatters = { python = { "ruff_organize_imports", "ruff_format" } },
}
