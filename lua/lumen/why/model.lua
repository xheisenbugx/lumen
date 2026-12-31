-- Store findings independently of Markdown and of the row numbers in the UI.
local M = {}
function M.new(buf, filter)
  local rows = {}
  local section
  local model = {}
  function model.add(text)
    if text and text:sub(1, 3) == "## " then
      section = text:sub(4)
    end
    if not filter or not section or filter == section then
      rows[#rows + 1] = { section = section, text = text or "" }
    end
  end
  function model.item(mark, text, fix)
    if filter and section and section ~= filter then
      return
    end
    local action
    if fix then
      action = { label = fix, buf = buf, kind = fix:sub(1, 1) == ":" and "command" or "keys" }
      local pack = fix:match("^:Lumen packs enable (.+)$")
      if pack then
        action.kind, action.name = "pack", pack
      elseif fix == "<leader>uF" or fix == "<leader>uf" then
        action.kind = "format"
      end
    end
    rows[#rows + 1] = { section = section, text = text, mark = mark, action = action }
  end
  function model.render()
    local lines, actions, findings = {}, {}, {}
    for _, row in ipairs(rows) do
      lines[#lines + 1] = row.mark and (row.mark .. " " .. row.text) or row.text
      if row.mark then
        findings[#findings + 1] = row
      end
      if row.action then
        actions[#lines], actions[#lines + 1] = row.action, row.action
        lines[#lines + 1] = "   → `" .. row.action.label .. "`"
      end
    end
    return lines, actions, findings
  end
  return model
end
return M
