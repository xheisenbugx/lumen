-- Explicit provisioning only. The editor's background installs stay disabled.
local function run()
  require("mason")
  local registry = require("mason-registry")
  local ready
  registry.refresh(function(ok)
    ready = ok
  end)
  assert(vim.wait(60000, function()
    return ready ~= nil
  end) and ready, "Mason registry unavailable")
  local failed, pending = {}, 0
  for _, name in ipairs({ "vtsls", "vue-language-server", "gopls", "rust-analyzer", "basedpyright" }) do
    local pkg = registry.get_package(name)
    if not pkg:is_installed() then
      pending = pending + 1
      pkg:install({}, function(ok)
        pending = pending - 1
        if not ok then
          table.insert(failed, name)
        end
      end)
    end
  end
  assert(
    vim.wait(480000, function()
      return pending == 0
    end, 100),
    "Mason installation timeout"
  )
  assert(#failed == 0, "Mason failed to install " .. table.concat(failed, ", "))
end
local ok, err = pcall(run)
if not ok then
  print(err)
  vim.cmd("cquit 1")
end
vim.cmd("qa!")
