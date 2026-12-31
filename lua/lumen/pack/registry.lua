return function(M)
  local available ---@type string[]?

  ---@return string[]
  function M.available()
    if available then
      return available
    end
    local names = {}
    -- Lumen's own packs (found next to this file: while lazy.nvim reads specs, Lumen is not on
    -- the runtimepath yet), plus custom packs in your config: lua/lumen/packs/<name>.lua
    local here = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/../packs"
    local files = vim.fn.glob(here .. "/*.lua", false, true)
    vim.list_extend(files, vim.fn.glob(vim.fn.stdpath("config") .. "/lua/lumen/packs/*.lua", false, true))
    for _, file in ipairs(files) do
      names[#names + 1] = vim.fn.fnamemodify(file, ":t:r")
    end
    table.sort(names)
    available = vim.fn.uniq(names) --[[@as string[] ]]
    return available
  end

  --- whether a pack file exists
  ---@param name string
  function M.exists(name)
    return vim.tbl_contains(M.available(), name)
  end

  ---@param name string
  ---@return lumen.Pack?
  function M.get(name)
    local ok, pack = pcall(require, "lumen.packs." .. name)
    if not ok then
      vim.schedule(function()
        Lumen.error(("pack `%s` failed to load:\n%s"):format(name, pack))
      end)
      return
    end
    return pack
  end
end
