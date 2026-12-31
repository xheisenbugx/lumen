return function(M)
  --- Neovim, Lumen, plugin manager and pack facts (doctor header and bug reports)
  ---@return string[]
  function M.environment()
    local v = vim.version()
    local stats = package.loaded["lazy"] and require("lazy").stats() or { count = 0, loaded = 0 }
    local packs = vim.tbl_keys(require("lumen.packs").enabled())
    table.sort(packs)
    return {
      ("Neovim %d.%d.%d%s · Lumen %s · %s"):format(
        v.major,
        v.minor,
        v.patch,
        v.prerelease and ("-" .. tostring(v.prerelease)) or "",
        require("lumen").version,
        vim.uv.os_uname().sysname
      ),
      ("%d plugins (%d loaded) · update channel `%s`"):format(
        stats.count,
        stats.loaded,
        require("lumen.config").update_channel or "stable"
      ),
      "packs: " .. (#packs > 0 and table.concat(packs, ", ") or "none"),
    }
  end

  local CAPS = {
    hover = "textDocument/hover",
    definition = "textDocument/definition",
    references = "textDocument/references",
    rename = "textDocument/rename",
    ["code actions"] = "textDocument/codeAction",
    formatting = "textDocument/formatting",
    ["inlay hints"] = "textDocument/inlayHint",
    symbols = "textDocument/documentSymbol",
    folding = "textDocument/foldingRange",
    ["semantic tokens"] = "textDocument/semanticTokens/full",
    ["inline completion"] = "textDocument/inlineCompletion",
  }

  --- last log lines that mention this server (errors and warnings only)
  ---@param sname string
  ---@param max integer
  function M.log_tail(sname, max)
    local ok, path = pcall(vim.lsp.log.get_filename)
    if not ok or not path or vim.fn.filereadable(path) == 0 then
      return {}
    end
    local size = vim.fn.getfsize(path)
    local f = io.open(path, "r")
    if not f then
      return {}
    end
    -- the log can be large: only read its last 256 KB
    if size > 262144 then
      f:seek("set", size - 262144)
    end
    local text = f:read("*a") or ""
    f:close()
    local hits = {}
    for line in text:gmatch("[^\n]+") do
      if line:find('"' .. sname .. '"', 1, true) and (line:find("^%[ERROR%]") or line:find("^%[WARN%]")) then
        hits[#hits + 1] = line
      end
    end
    return vim.list_slice(hits, math.max(1, #hits - max + 1), #hits)
  end

  --- deep facts about one server: binary, Mason, root trace, capabilities, log
  ---@param sname string
  ---@param cfg table resolved vim.lsp.config
  ---@param client? vim.lsp.Client attached client, if any
  ---@param buf integer
  ---@return string[]
  function M.server_details(sname, cfg, client, buf)
    local out = {}
    if type(cfg.cmd) == "table" and type(cfg.cmd[1]) == "string" then
      local path = vim.fn.exepath(cfg.cmd[1])
      out[#out + 1] = ("command `%s` → %s"):format(
        table.concat(cfg.cmd, " "):sub(1, 80),
        path ~= "" and ("`" .. vim.fn.fnamemodify(path, ":~") .. "`") or "not found on $PATH"
      )
    else
      out[#out + 1] = "command resolved at start by lspconfig (function `cmd`)"
    end
    local servers = package.loaded["lumen.lsp"] and require("lumen.lsp").servers or {}
    local pkg = (servers[sname] or {}).mason and require("lumen.lsp").package_for(sname)
    if pkg then
      local reg_ok, registry = pcall(require, "mason-registry")
      local state = reg_ok
          and registry.has_package(pkg)
          and (registry.is_installed(pkg) and "installed" or "not installed")
        or "unknown"
      out[#out + 1] = ("Mason package `%s`: %s"):format(pkg, state)
    else
      out[#out + 1] = "not managed by Mason (bring your own binary)"
    end
    local markers = cfg.root_markers and vim.iter(cfg.root_markers):flatten():totable()
    if client then
      out[#out + 1] = ("root `%s`"):format(
        client.root_dir and vim.fn.fnamemodify(client.root_dir, ":~") or "none (single file)"
      )
      local caps = {}
      for label, method in pairs(CAPS) do
        if client:supports_method(method, buf) then
          caps[#caps + 1] = label
        end
      end
      table.sort(caps)
      out[#out + 1] = "supports: " .. (#caps > 0 and table.concat(caps, ", ") or "nothing Lumen maps")
    elseif markers then
      local found = vim.fs.root(buf, markers)
      out[#out + 1] = ("root markers %s → %s"):format(
        table.concat(markers, ", "),
        found and ("found `" .. vim.fn.fnamemodify(found, ":~") .. "`") or "none found above this file"
      )
    end
    for _, line in ipairs(M.log_tail(sname, 3)) do
      out[#out + 1] = "log: " .. line:gsub("%s+", " "):sub(1, 180)
    end
    return out
  end

  --- replace your home directory with `~` everywhere in `value` (strings, nested tables)
  ---@param value any
  ---@param home string
  local function redact(value, home)
    if type(value) == "string" then
      -- plain find/replace: home paths can contain pattern characters
      local out, i = {}, 1
      while true do
        local s, e = value:find(home, i, true)
        if not s then
          break
        end
        out[#out + 1] = value:sub(i, s - 1) .. "~"
        i = e + 1
      end
      out[#out + 1] = value:sub(i)
      return table.concat(out)
    elseif type(value) == "table" then
      local out = {}
      for k, v in pairs(value) do
        out[k] = redact(v, home)
      end
      return out
    end
    return value
  end
  M._redact = redact -- for tests

  --- the doctor report as data, for bug reports and AI assistants. It's meant to be pasted in public,
  --- so your home directory becomes `~` everywhere, log lines included.
  ---@param buf? integer
  function M.json(buf)
    buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
    local servers = {}
    for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
      servers[#servers + 1] = { name = c.name, root = c.root_dir, attached = true }
    end
    local lines, _, findings = M.report(buf, { deep = true })
    local data = {
      findings = findings,
      environment = M.environment(),
      file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":~:."),
      filetype = vim.bo[buf].filetype,
      attached = servers,
      report = lines,
    }
    local home = vim.uv.os_homedir()
    if home and #home > 1 then
      data = redact(data, vim.fs.normalize(home))
    end
    return vim.json.encode(data)
  end
end
