return function(M)
  --- runs inside a headless child Neovim: load everything, report errors, exit
  function M.selftest()
    local errors = {}
    local notify = vim.notify
    -- only real breakage counts: lazy.nvim load/config failures (not e.g. "Copilot: please sign in")
    vim.notify = function(msg, level, opts)
      local title = type(opts) == "table" and opts.title or ""
      if level == vim.log.levels.ERROR and (title == "lazy.nvim" or tostring(msg):find("Failed to")) then
        errors[#errors + 1] = tostring(msg)
      end
      return notify(msg, level, opts)
    end
    local function finish()
      io.stdout:write(vim.json.encode({ errors = errors }) .. "\n")
      vim.cmd(#errors == 0 and "qa!" or "cquit 1")
    end
    local function run()
      vim.cmd.edit(vim.fn.stdpath("config") .. "/init.lua")
      for _, plugin in pairs(require("lazy.core.config").plugins) do
        local ok, err = pcall(require("lazy").load, { plugins = { plugin.name } })
        if not ok then
          errors[#errors + 1] = plugin.name .. ": " .. tostring(err)
        end
      end
      for _, mod in ipairs({ "statusline", "tabline", "winbar" }) do
        local ok, err = pcall(require("lumen.ui." .. mod).render)
        if not ok then
          errors[#errors + 1] = "lumen " .. mod .. ": " .. tostring(err)
        end
      end
      -- let scheduled work (plugin setups, FileType handlers, highlighting) run: its errors are
      -- printed to stderr, which verify() reads. v:errmsg is not used: plugins routinely leave
      -- errors there that they caught themselves.
      vim.defer_fn(finish, 1000)
    end
    -- start once startup is over rather than after a guessed delay
    if vim.v.vim_did_enter == 1 then
      vim.schedule(run)
    else
      vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = vim.schedule_wrap(run) })
    end
  end

  --- error lines a headless Neovim printed (it writes error messages to stderr): Lua errors in
  --- autocmds and callbacks never reach vim.notify
  ---@param stderr string
  ---@return string[]
  function M.stderr_errors(stderr)
    local out, keep = {}, false
    for line in (stderr or ""):gmatch("[^\r\n]+") do
      if line:find("^E%d+:") or line:find("^Error") or line:find("^Lua callback") then
        keep = true
      elseif not line:find("^%s") and not line:find("^stack traceback") then
        keep = false
      end
      if keep then
        out[#out + 1] = line
      end
    end
    return out
  end

  ---@param cb fun(ok:boolean, errors:string[])
  function M.verify(cb)
    local cmd = { vim.v.progpath, "--headless", "-c", "lua require('lumen.update').selftest()" }
    -- LUMEN_SELFTEST: the child starts no Mason or parser installs (it quits before they'd finish)
    vim.system(cmd, { text = true, timeout = 60000, env = { LUMEN_SELFTEST = "1" } }, function(out)
      local errors = {}
      for line in (out.stdout or ""):gmatch("[^\n]+") do
        local ok, data = pcall(vim.json.decode, line)
        if ok and type(data) == "table" and data.errors then
          errors = data.errors
        end
      end
      vim.list_extend(errors, M.stderr_errors(out.stderr))
      if out.code ~= 0 and #errors == 0 then
        errors = { ("headless Neovim exited with code %d"):format(out.code), out.stderr or "" }
      end
      vim.schedule(function()
        cb(out.code == 0 and #errors == 0, errors)
      end)
    end)
  end
end
