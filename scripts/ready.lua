-- Loaded with --cmd, before the starter. Poll only during this benchmark.
local start = vim.uv.hrtime()
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    local buf = vim.api.nvim_get_current_buf()
    local pending = {
      treesitter = function()
        return vim.treesitter.highlighter.active[buf]
      end,
      lua_ls = function()
        local c = vim.lsp.get_clients({ bufnr = buf, name = "lua_ls" })[1]
        return c and c.initialized
      end,
      gitsigns = function()
        return vim.b[buf].gitsigns_status_dict
      end,
    }
    local function sample()
      local ms = (vim.uv.hrtime() - start) / 1e6
      for name, ready in pairs(pending) do
        if ready() then
          io.stdout:write(("%s %.1f ms\n"):format(name, ms))
          pending[name] = nil
        end
      end
      if not next(pending) then
        vim.cmd("qa!")
      elseif ms > 15000 then
        io.stderr:write("Not ready after 15s: " .. table.concat(vim.tbl_keys(pending), ", ") .. "\n")
        vim.cmd("cquit 1")
      else
        vim.defer_fn(sample, 5)
      end
    end
    vim.schedule(sample)
  end,
})
