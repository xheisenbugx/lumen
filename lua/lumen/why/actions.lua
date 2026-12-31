return function(M)
  --- the command a report line points to: the `→` fix on this line or the next one
  ---@param lines string[]
  ---@param lnum integer 1-based
  ---@return string?
  function M.fix_at(lines, lnum)
    for i = lnum, math.min(lnum + 1, #lines) do
      local cmd = (lines[i] or ""):match("^%s*→ `(.-)`%s*$")
      if cmd then
        return cmd
      end
      -- the line after a status line is its fix; stop at the next status line
      if i > lnum and not lines[i]:match("^%s*→") then
        break
      end
    end
  end

  -- Presentation never determines what executes. Reject stale repairs if the
  -- originating window changed while a report was open.
  function M.run(action, origin)
    if not vim.api.nvim_win_is_valid(origin) or vim.api.nvim_win_get_buf(origin) ~= action.buf then
      return Lumen.warn("The original buffer changed. Run :Lumen why again.")
    end
    vim.api.nvim_set_current_win(origin)
    local cmd = action.label
    if action.kind == "settings" then
      return require("lumen.settings").open(action.topic)
    end
    if action.kind == "wrap" then
      if vim.wo.wrap ~= action.value then
        return Lumen.warn("Wrap changed. Refresh the report.")
      end
      vim.wo.wrap = not action.value
      return Lumen.notify("Wrap is now " .. (vim.wo.wrap and "on" or "off") .. " for this window")
    end
    if action.kind == "pack" then
      local packs = require("lumen.packs")
      if not packs.exists(action.name) or packs.enabled()[action.name] then
        return Lumen.warn("Pack selection changed. Refresh the report.")
      end
      packs.toggle(action.name, true)
      if not packs.enabled()[action.name] then
        return Lumen.warn("Pack is still disabled. Check :Lumen packs")
      end
      return
    end
    if action.kind == "format" then
      if cmd == "<leader>uF" then
        if vim.b.lumen_autoformat ~= false then
          return Lumen.warn("Buffer setting changed. Refresh the report.")
        end
        if vim.g.lumen_autoformat == false then
          vim.b.lumen_autoformat = true
        else
          vim.b.lumen_autoformat = nil
        end
      else
        if vim.b.lumen_autoformat ~= nil or vim.g.lumen_autoformat ~= false then
          return Lumen.warn("Global setting changed. Refresh the report.")
        end
        vim.g.lumen_autoformat = true
        require("lumen.remember").set("toggle.format_on_save_global", true, require("lumen.config").format_on_save)
      end
      local _, remaining = M.report(action.buf, { topic = "format" })
      for _, repair in pairs(remaining) do
        if repair.kind == "format" then
          return Lumen.warn("Format on save is still disabled. Run :Lumen why format")
        end
      end
      return Lumen.notify("Format on save enabled · :Lumen why format")
    end
    if cmd:sub(1, 1) == ":" then
      local args = vim.split(cmd:sub(2), " ", { plain = true })
      local command = table.remove(args, 1)
      local ok, err = pcall(vim.api.nvim_cmd, { cmd = command, args = args, magic = { bar = false, file = false } }, {})
      if not ok then
        Lumen.error(("`%s` failed: %s"):format(cmd, err))
      else
        Lumen.notify(("ran `%s`"):format(cmd))
      end
    elseif cmd:find("^<") then
      local keys = cmd:gsub("<leader>", function()
        return vim.g.mapleader or "\\"
      end)
      vim.api.nvim_feedkeys(vim.keycode(keys), "m", false)
    else
      Lumen.notify(cmd)
    end
  end
end
