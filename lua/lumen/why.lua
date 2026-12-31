-- :Lumen why — explain everything Lumen does (and doesn't do) for the current buffer:
-- language pack, treesitter, language servers, formatting, linting, project root.
-- Every problem comes with the command that fixes it.

local M = {}
require("lumen.why.doctor")(M)
require("lumen.why.actions")(M)
require("lumen.why.render")(M)

local OK, NO, WARN, INFO = "✓", "✗", "!", "·"

---@param ft string
local function pack_for(ft)
  local packs = require("lumen.packs")
  local enabled = packs.enabled()
  for _, name in ipairs(packs.available()) do
    local p = packs.get(name)
    if p and vim.tbl_contains(p.ft or {}, ft) then
      return name, enabled[name] == true
    end
  end
end

--- Mason package for a conform formatter / nvim-lint linter name: names often differ
--- (`ruff_format` → ruff, `biome-check` → biome), and some tools aren't in Mason at all
---@param name string
---@return string?
function M.mason_pkg(name)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return
  end
  for _, pkg in ipairs({ name, name:match("^(.-)[_-]") }) do
    if registry.has_package(pkg) then
      return pkg
    end
  end
end

local function mason_fix(name)
  local pkg = M.mason_pkg(name)
  return pkg and (":MasonInstall " .. pkg) or nil
end

local function exe(cmd)
  if type(cmd) == "table" and type(cmd[1]) == "string" then
    return cmd[1], vim.fn.executable(cmd[1]) == 1
  end
end

---@param buf? integer
---@param opts? {deep?: boolean, topic?:string,mode?:string} deep = :Lumen doctor (binaries, Mason, root trace, capabilities, log tail)
function M.report(buf, opts)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local deep = opts and opts.deep
  local ft = vim.bo[buf].filetype
  local name = vim.api.nvim_buf_get_name(buf)
  local topic = opts and opts.topic
  local sections = {
    format = "Formatting",
    diagnostics = "Linting",
    lint = "Linting",
    parser = "Treesitter",
    lsp = "Language servers",
    pack = "Language pack",
  }
  local server = topic and ((package.loaded["lumen.lsp"] or {}).servers or {})[topic]
  if opts and opts.inspect then
    return require("lumen.why.inspect").key(topic, opts.mode), {}
  end
  if topic and not sections[topic] and not server then
    local inspect = require("lumen.why.inspect")
    local owner, on = inspect.server_pack(topic)
    if owner then
      local heading = "# Server · " .. topic
      if on then
        local reason = require("lumen.packs").pending(owner, true) and "Restart to apply the pack."
          or "Check server overrides or open a matching file."
        return { heading, owner .. " is enabled but this server is not registered.", reason }, {}
      end
      local fix = ":Lumen packs enable " .. owner
      local action = { kind = "pack", label = fix, buf = buf, name = owner }
      return { heading, owner .. " is disabled.", "   → `" .. fix .. "`" }, { [2] = action, [3] = action }
    end
    local lines = inspect.topic(topic, buf, opts.mode)
    local key = ({ wrap = "wrap", slow = "profile", project = "setup" })[topic]
    if not key then
      for _, field in ipairs(require("lumen.settings").schema) do
        if field[1] == topic then
          key = "settings"
          break
        end
      end
    end
    if key then
      local label = key == "wrap" and "<leader>uw" or ":Lumen " .. key
      if key == "settings" then
        label = label .. " " .. topic
      end
      lines[#lines + 1] = "   → `" .. label .. "`"
      local action = { kind = key, label = label, buf = buf, topic = topic, value = vim.wo.wrap }
      return lines, { [#lines] = action, [#lines - 1] = action }
    end
    return lines, {}
  end
  local model = require("lumen.why.model").new(buf, server and "Language servers" or sections[topic])
  local add, item = model.add, model.item
  add(
    ("# %s — `%s`"):format(deep and "Doctor" or "Why", name ~= "" and vim.fn.fnamemodify(name, ":~:.") or "[No Name]")
  )
  add()
  if deep then
    add("## Environment")
    for _, line in ipairs(M.environment()) do
      item(INFO, line)
    end
    add()
  end
  add(
    ("filetype **%s** · buftype **%s**"):format(
      ft ~= "" and ft or "none",
      vim.bo[buf].buftype ~= "" and vim.bo[buf].buftype or "file"
    )
  )
  add()

  -- terminals, quickfix, scratch buffers…: no pack, parser or server can apply, so say that
  -- instead of reporting "no `` parser installed"
  if ft == "" then
    item(INFO, "this buffer has no filetype, so no language pack, parser, server, formatter or linter applies")
    if name ~= "" and vim.bo[buf].buftype == "" then
      item(INFO, "set one with `:setfiletype <name>` if detection missed it")
    end
    return model.render()
  end

  -- ── pack ──
  add("## Language pack")
  local pack, on = pack_for(ft)
  if not pack then
    item(INFO, ft == "" and "no filetype, so no pack" or ("no Lumen pack targets `" .. ft .. "`"))
  elseif require("lumen.packs").pending(pack, on) then
    item(
      WARN,
      ("`%s` %s after restart"):format(pack, on and "enabled" or "disabled"),
      vim.fn.exists(":restart") == 2 and ":restart" or nil
    )
  elseif on then
    item(OK, ("`%s` enabled"):format(pack))
  else
    item(NO, ("`%s` exists but is disabled"):format(pack), ":Lumen packs enable " .. pack)
  end
  -- toolchains Mason can't install: a missing `go` otherwise surfaces as a confusing gopls failure
  if pack then
    for _, bin in ipairs(require("lumen.packs").missing(require("lumen.packs").get(pack) or {})) do
      item(NO, ("`%s` not found on PATH — the `%s` pack needs it (install it yourself)"):format(bin, pack))
    end
  end
  add()

  -- ── treesitter ──
  add("## Treesitter")
  local lang = vim.treesitter.language.get_lang(ft) or ft
  local has_parser = pcall(vim.treesitter.language.add, lang) and vim.treesitter.language.add(lang)
  local active = vim.treesitter.highlighter.active[buf] ~= nil
  if ft == "" then
    item(INFO, "no filetype, so no parser")
  elseif active then
    item(OK, ("highlighting with the `%s` parser"):format(lang))
  elseif has_parser then
    item(WARN, ("parser `%s` installed but highlighting is off"):format(lang), "<leader>uT")
  else
    local known = Lumen.is_loaded("nvim-treesitter") and require("nvim-treesitter.parsers")[lang]
    if known or not Lumen.is_loaded("nvim-treesitter") then
      item(NO, ("no `%s` parser installed"):format(lang), known and (":TSInstall " .. lang) or nil)
    else
      -- e.g. org (org.nvim highlights it itself): nothing to install, so nothing is wrong
      item(INFO, ("no treesitter parser exists for `%s` (regular syntax highlighting)"):format(lang))
    end
  end
  add()

  -- ── lsp ──
  add("## Language servers")
  local attached = {}
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    attached[c.name] = c
  end
  local seen = 0
  local servers = package.loaded["lumen.lsp"] and require("lumen.lsp").servers or {}
  local names = vim.tbl_keys(servers)
  table.sort(names)
  for _, sname in ipairs(server and { topic } or names) do
    local cfg = vim.lsp.config[sname] or {}
    if server or (cfg.filetypes and vim.tbl_contains(cfg.filetypes, ft)) then
      seen = seen + 1
      local c = attached[sname]
      if c then
        item(
          OK,
          ("`%s` attached — root `%s`"):format(
            sname,
            c.root_dir and vim.fn.fnamemodify(c.root_dir, ":~") or "single file"
          )
        )
        attached[sname] = nil
      else
        local bin, found = exe(cfg.cmd)
        local pkg = servers[sname].mason and require("lumen.lsp").package_for(sname)
        -- many lspconfig servers have a function `cmd`: then ask Mason whether the package is there
        local reg_ok, registry = pcall(require, "mason-registry")
        local pkg_missing = not bin and pkg and reg_ok and registry.has_package(pkg) and not registry.is_installed(pkg)
        if (bin and not found) or pkg_missing then
          item(
            NO,
            bin and ("`%s` not installed (`%s` not on $PATH)"):format(sname, bin)
              or ("`%s` not installed (Mason package `%s` missing)"):format(sname, pkg),
            pkg and (":MasonInstall " .. pkg) or nil
          )
        else
          local markers = cfg.root_markers and table.concat(vim.iter(cfg.root_markers):flatten():totable(), ", ")
          item(
            WARN,
            ("`%s` installed but not attached%s"):format(
              sname,
              markers and (" — needs a project root with one of: " .. markers) or ""
            ),
            ":LspInfo"
          )
        end
      end
      if deep or server then
        for _, line in ipairs(M.server_details(sname, cfg, c, buf)) do
          add("   · " .. line)
        end
      end
    end
  end
  for cname in pairs(server and {} or attached) do
    item(OK, ("`%s` attached (not managed by Lumen)"):format(cname))
    seen = seen + 1
  end
  if seen == 0 then
    item(
      INFO,
      ft == "" and "no language server (no filetype)" or ("no language server configured for `" .. ft .. "`"),
      pack and not on and (":Lumen packs enable " .. pack) or nil
    )
  end
  add()

  -- ── formatting ──
  add("## Formatting")
  local fos = vim.b[buf].lumen_autoformat
  local scope = fos == nil and "global" or "buffer"
  if fos == nil then
    fos = vim.g.lumen_autoformat ~= false
  end
  item(
    fos and OK or INFO,
    ("format on save is **%s** (%s setting)"):format(fos and "on" or "off", scope),
    (not fos) and (scope == "buffer" and "<leader>uF" or "<leader>uf") or nil
  )
  if topic == "format" then
    local config = require("lumen.config")
    item(INFO, "Configured by " .. config.source("format_on_save") .. " · " .. tostring(config.format_on_save))
    item(
      INFO,
      "Global value · "
        .. tostring(vim.g.lumen_autoformat)
        .. " · buffer override · "
        .. tostring(vim.b[buf].lumen_autoformat)
    )
  end
  if Lumen.is_loaded("conform.nvim") or Lumen.has("conform.nvim") then
    local conform = require("conform")
    local configured = conform.list_formatters_for_buffer(buf)
    for _, f in ipairs(configured) do
      local fname = type(f) == "table" and f[1] or f
      if type(fname) == "string" then
        local info = conform.get_formatter_info(fname, buf)
        if info.available then
          item(OK, ("`%s` available"):format(fname))
        else
          item(NO, ("`%s` unavailable — %s"):format(fname, info.available_msg or "?"), mason_fix(fname))
        end
      end
    end
    local run, lsp = conform.list_formatters_to_run(buf)
    local run_names = vim.tbl_map(function(f)
      return f.name
    end, run)
    if #run_names > 0 then
      item(INFO, "will run: " .. table.concat(run_names, " → ") .. (lsp and " + LSP" or ""))
    elseif lsp then
      local fmt = vim.tbl_map(function(c)
        return c.name
      end, vim.lsp.get_clients({ bufnr = buf, method = "textDocument/formatting" }))
      item(INFO, "will format with LSP: " .. table.concat(fmt, ", "))
    else
      item(WARN, "nothing will format this file", pack and not on and (":Lumen packs enable " .. pack) or nil)
    end
  end
  add()

  -- ── linting ──
  add("## Linting")
  local lint_ok, lint = pcall(require, "lint")
  local linters = lint_ok and (lint.linters_by_ft[ft] or {}) or {}
  if #linters == 0 then
    item(INFO, "no extra linters (diagnostics come from language servers)")
  end
  for _, l in ipairs(linters) do
    -- linter definitions and their `cmd` can be functions that throw: one bad linter must not
    -- take the whole report down
    local resolved, cmd = pcall(function()
      local def = lint.linters[l]
      def = type(def) == "function" and def() or def
      local c = def and def.cmd
      return type(c) == "function" and c() or c
    end)
    cmd = resolved and type(cmd) == "string" and cmd or nil
    if cmd and vim.fn.executable(cmd) == 1 then
      item(OK, ("`%s` runs on save / read / insert-leave"):format(l))
    else
      item(NO, ("`%s` not installed"):format(l), mason_fix(l))
    end
  end
  if topic == "diagnostics" then
    item(INFO, "Display configured by " .. require("lumen.config").source("diagnostics"), ":Lumen settings diagnostics")
    item(INFO, "Diagnostics enabled · " .. tostring(vim.diagnostic.is_enabled({ bufnr = buf })))
  end
  local counts = vim.diagnostic.count(buf)
  local sev = vim.diagnostic.severity
  item(
    INFO,
    ("diagnostics now: %d errors · %d warnings · %d info · %d hints — display mode **%s** (<leader>uv)"):format(
      counts[sev.ERROR] or 0,
      counts[sev.WARN] or 0,
      counts[sev.INFO] or 0,
      counts[sev.HINT] or 0,
      require("lumen.diagnostics").mode
    )
  )
  add()

  -- ── root ──
  add("## Project root")
  local root, how = Lumen.root.info(buf)
  item(INFO, ("`%s` — from %s"):format(vim.fn.fnamemodify(root, ":~"), how))
  add()

  -- ── markdown ──
  if ft == "markdown" then
    add("## Markdown rendering")
    if package.loaded["render-markdown"] then
      local on_md = require("render-markdown").get()
      item(
        on_md and OK or WARN,
        "render-markdown " .. (on_md and "enabled" or "disabled"),
        not on_md and "<leader>um" or nil
      )
    else
      item(NO, "render-markdown not loaded", "enable the `markdown` pack")
    end
    add()
  end

  return model.render()
end

return M
