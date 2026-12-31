return function(M, read, write_lock, lockfile, changed)
  ---@param path string snapshot to restore
  function M.restore(path)
    local s = read(path)
    if not s then
      return Lumen.error("snapshot not found: " .. path)
    end
    write_lock(s)
    Lumen.notify("Restoring plugins from " .. vim.fn.fnamemodify(path, ":t") .. "…")
    -- blocking, for the same reason as step(): see above
    require("lazy.manage").restore({ wait = true, show = true })
    M.update_parsers(function()
      require("lumen.packs").prompt_restart("Plugins rolled back")
    end, false)
  end

  function M.pick_rollback()
    local snaps = M.snapshots()
    if #snaps == 0 then
      return Lumen.warn("No snapshots yet — they are created by :Lumen update")
    end
    local current = read(lockfile())
    vim.ui.select(snaps, {
      prompt = "Roll back plugins to",
      format_item = function(s)
        local n = #changed(read(s.path), current)
        return ("%s   (%d plugins differ from now)"):format(s.date, n)
      end,
    }, function(choice)
      if choice then
        M.restore(choice.path)
      end
    end)
  end
end
