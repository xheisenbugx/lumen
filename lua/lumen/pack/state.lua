return function(M)
  local session_dir = vim.uv.cwd()

  local state_file = vim.fn.stdpath("state") .. "/lumen/packs.json"

  local function clean(state)
    for _, k in ipairs({ "enabled", "disabled", "dismissed" }) do
      state[k] = require("lumen.state").strings(state[k])
    end
    if type(state.projects) ~= "table" then
      state.projects = {}
    end
    return state
  end

  function M.state()
    return clean(require("lumen.state").read(state_file))
  end

  function M.save(state)
    return require("lumen.state").change(state_file, function()
      return clean(state)
    end)
  end

  local function change(edit)
    return require("lumen.state").change(state_file, function(state)
      edit(clean(state))
    end)
  end

  ---@param name string
  ---@param on boolean
  local function set(state, name, on)
    local function remove(list)
      return vim.tbl_filter(function(n)
        return n ~= name
      end, list)
    end
    if not on then
      for dir, list in pairs(state.projects) do
        if
          type(dir) == "string"
          and (session_dir == dir or vim.startswith(session_dir, dir .. "/"))
          and vim.tbl_contains(require("lumen.state").strings(list), name)
        then
          state.projects[dir] = remove(require("lumen.state").strings(list))
          return
        end
      end
    end
    state.enabled = remove(state.enabled)
    state.disabled = remove(state.disabled)
    local in_config = vim.tbl_contains(require("lumen.config").packs or {}, name)
    if on and not in_config then
      table.insert(state.enabled, name)
    elseif not on and in_config then
      table.insert(state.disabled, name)
    end
  end

  function M.set(name, on)
    return change(function(state)
      set(state, name, on)
    end)
  end

  function M.enable_many(names, dir, defer)
    local before = M.enabled()
    if dir and session_dir ~= dir and not vim.startswith(session_dir, dir .. "/") then
      return Lumen.warn("Restart inside " .. dir .. " to configure this project")
    end
    if
      change(function(state)
        if dir then
          local list = require("lumen.state").strings(state.projects[dir])
          for _, name in ipairs(names) do
            if not vim.tbl_contains(list, name) then
              list[#list + 1] = name
            end
          end
          state.projects[dir] = list
        else
          for _, name in ipairs(names) do
            set(state, name, true)
          end
        end
      end)
    then
      if not defer then
        M.changed(before, M.enabled())
      end
      return true
    end
  end

  ---@param name string
  function M.dismiss(name)
    change(function(state)
      if not vim.tbl_contains(state.dismissed, name) then
        table.insert(state.dismissed, name)
      end
    end)
  end

  --- packs you chose: lua/config/lumen.lua, then :Lumen packs state, plus the project's .lumen.lua
  ---@return table<string, boolean>
  local function chosen()
    local state = M.state()
    local set = {}
    for _, name in ipairs(require("lumen.config").packs or {}) do
      set[name] = true
    end
    for _, name in ipairs(state.enabled) do
      set[name] = true
    end
    for _, name in ipairs(state.disabled) do
      set[name] = nil
    end
    for dir, list in pairs(state.projects) do
      if type(dir) == "string" and (session_dir == dir or vim.startswith(session_dir, dir .. "/")) then
        for _, name in ipairs(require("lumen.state").strings(list)) do
          set[name] = true
        end
      end
    end
    for _, name in ipairs(require("lumen.project").packs()) do
      set[name] = true
    end
    return set
  end

  --- enabled packs, including the packs they extend
  ---@return table<string, boolean> enabled, table<string, string> via dependency → the pack that pulled it in
  function M.enabled()
    local set, via = chosen(), {}
    local queue = vim.tbl_keys(set)
    table.sort(queue)
    while #queue > 0 do
      local name = table.remove(queue, 1)
      -- a quiet require, not M.get: a typo in config.packs is reported once, by specs(), and
      -- M.exists() would glob the packs dirs during startup
      local ok, p = pcall(require, "lumen.packs." .. name)
      for _, dep in ipairs(ok and type(p) == "table" and p.extends or {}) do
        if not set[dep] then
          set[dep], via[dep] = true, name
          queue[#queue + 1] = dep
        end
      end
    end
    return set, via
  end
end
