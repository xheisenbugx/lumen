-- The candidate lives outside lazy.nvim's mutable lockfile. Check disk after
-- restore: a successful process exit alone does not guarantee a successful checkout.
local function verify()
  local plugins = require("lazy.core.config").plugins
  local lock = vim.json.decode(table.concat(vim.fn.readfile(vim.env.LUMEN_CANDIDATE), "\n"))
  local git = require("lazy.manage.git")
  for name, info in pairs(lock) do
    if name ~= "lumen" and (vim.env.LUMEN_LOCK_SUBSET ~= "1" or plugins[name]) then
      local plugin = assert(plugins[name], "Missing plugin " .. name)
      local disk = assert(git.info(plugin.dir), "Missing checkout " .. name)
      assert(disk.commit == info.commit, ("%s expected %s, found %s"):format(name, info.commit, disk.commit))
    end
  end
  for name, plugin in pairs(plugins) do
    if not plugin._.is_local then
      assert(lock[name], "Unvetted plugin " .. name)
    end
  end
  if vim.env.LUMEN_ALL_PACKS == "1" then
    local function opts(name)
      return require("lazy.core.plugin").values(plugins[name], "opts", false)
    end
    local servers = opts("nvim-lspconfig").servers
    for _, name in ipairs({ "basedpyright", "ruff", "gopls", "rust_analyzer", "vue_ls", "vtsls", "eslint" }) do
      assert(servers[name], "Missing LSP server " .. name)
    end
    assert(vim.tbl_contains(servers.vtsls.filetypes, "vue"), "Missing Vue TS integration")
    local formatters = opts("conform.nvim").formatters_by_ft
    for _, ft in ipairs({ "python", "go", "typescript", "vue" }) do
      assert(formatters[ft], "Missing formatters for " .. ft)
    end
    for _, name in ipairs({
      "neotest-python",
      "neotest-vitest",
      "neotest-golang",
      "neotest-rust",
      "nvim-dap",
      "nvim-dap-ui",
    }) do
      assert(plugins[name], "Missing adapter " .. name)
    end
  end
end
local ok, err = pcall(verify)
if not ok then
  io.stderr:write(tostring(err) .. "\n")
  vim.cmd("cquit 1")
end
vim.cmd("qa!")
