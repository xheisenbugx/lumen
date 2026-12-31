return function(M, read)
  -- ── what's new ───────────────────────────────────────────────

  local function lumen_dir()
    local plugin = require("lazy.core.config").plugins.lumen
    return plugin and plugin.dir
  end

  --- the version of Lumen on disk (after an update it's newer than the running one)
  ---@return string?
  function M.installed_version()
    local dir = lumen_dir()
    return dir and (read(dir .. "/lua/lumen/init.lua") or ""):match('M%.version = "([^"]+)"') or nil
  end

  --- NEWS.md sections (`## <version> …`), newest first
  ---@param text string
  ---@return {version:string, lines:string[]}[]
  function M.parse_news(text)
    local sections, cur = {}, nil
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
      local v = line:match("^## v?(%d+%.%d+%.%d+)")
      if v then
        cur = { version = v, lines = { line } }
        sections[#sections + 1] = cur
      elseif cur then
        cur.lines[#cur.lines + 1] = line
      end
    end
    return sections
  end

  --- the NEWS.md lines for versions newer than `since` (all of them when it's nil)
  ---@param since? string
  ---@return string[]
  function M.news_since(since)
    local dir = lumen_dir()
    local lines = {}
    for _, section in ipairs(M.parse_news(dir and read(dir .. "/NEWS.md") or "")) do
      local ok, newer = pcall(function()
        return not since or vim.version.gt(section.version, since)
      end)
      if ok and newer then
        vim.list_extend(lines, section.lines)
      end
    end
    return lines
  end

  --- :Lumen news — what's new, newest first
  ---@param since? string only versions after this one
  function M.news(since)
    local lines = M.news_since(since)
    if #lines == 0 then
      return Lumen.notify("No news")
    end
    table.insert(lines, 1, "# What's new in Lumen")
    table.insert(lines, 2, "")
    vim.cmd("botright new")
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].buftype, vim.bo[buf].bufhidden, vim.bo[buf].modifiable = "nofile", "wipe", false
    vim.bo[buf].filetype = "markdown"
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, silent = true, desc = "Close" })
  end

  --- after an update: the news since the version that was running, if Lumen moved
  ---@param old? string
  function M.show_news(old)
    local new = M.installed_version()
    local ok, newer = pcall(function()
      return old and new and vim.version.gt(new, old)
    end)
    if ok and newer and #M.news_since(old) > 0 then
      M.news(old)
    end
  end
end
