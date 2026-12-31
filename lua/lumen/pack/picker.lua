return function(M)
  --- interactive pack manager
  local items = {}
  for _, name in ipairs(M.available()) do
    local p = M.get(name) or {}
    items[#items + 1] = {
      text = name,
      name = name,
      desc = p.desc or table.concat(p.ft or {}, ", "),
      servers = table.concat(vim.tbl_keys(p.servers or {}), ", "),
    }
  end
  -- on/off and "needed by" for every item: toggling one pack can pull in the packs it extends
  local function mark()
    local enabled, via = M.enabled()
    for _, item in ipairs(items) do
      item.on, item.via = enabled[item.name] == true, via[item.name]
    end
  end
  mark()
  local before = M.enabled()
  if not _G.Snacks then
    -- snacks.nvim disabled: toggle one pack per pick
    return vim.ui.select(items, {
      prompt = "Language packs (toggle)",
      format_item = function(item)
        return ("%s %-12s %s"):format(item.on and "●" or "○", item.name, item.desc)
      end,
    }, function(item)
      if item then
        M.toggle(item.name, not item.on)
      end
    end)
  end
  Snacks.picker({
    title = "Language Packs · <cr> toggles",
    items = items,
    layout = { preset = "select" },
    format = function(item)
      return {
        { item.on and "● " or "○ ", item.on and "DiagnosticOk" or "Comment" },
        { ("%-12s"):format(item.name), item.on and "Title" or "Normal" },
        { item.desc, "Comment" },
        { M.pending(item.name, item.on) and " · pending" or "", "DiagnosticWarn" },
        { item.via and ("  needed by " .. item.via) or "", "DiagnosticInfo" },
        { item.servers ~= "" and ("  󰒋 " .. item.servers) or "", "SnacksPickerDir" },
      }
    end,
    confirm = function(picker, item)
      if not item then
        return
      end
      M.set(item.name, not item.on)
      mark()
      picker:find({ refresh = true })
    end,
    on_close = function()
      vim.schedule(function()
        M.changed(before, M.enabled())
      end)
    end,
  })
end
