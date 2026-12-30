-- Inspect manifests as data only. No package-manager commands or project code.
local M = {}
local function has(dir, name)
  return dir and vim.uv.fs_stat(dir .. "/" .. name) ~= nil
end
local function manifest(dir)
  local path = dir .. "/package.json"
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" or stat.size > 1024 * 1024 then
    return {}
  end
  return (require("lumen.state").read(path))
end

function M.manager(dir)
  while dir do
    local pkg = manifest(dir)
    local name = type(pkg.packageManager) == "string" and pkg.packageManager:match("^([%a]+)@")
    if vim.tbl_contains({ "npm", "bun", "pnpm", "yarn" }, name) then
      return name, dir
    end
    for _, pair in ipairs({
      { "bun.lock", "bun" },
      { "bun.lockb", "bun" },
      { "pnpm-lock.yaml", "pnpm" },
      { "yarn.lock", "yarn" },
      { "package-lock.json", "npm" },
    }) do
      if has(dir, pair[1]) then
        return pair[2], dir
      end
    end
    if has(dir, ".git") then
      break
    end
    local parent = vim.fs.dirname(dir)
    if not parent or parent == dir then
      break
    end
    dir = parent
  end
  return "npm"
end

local markers = {
  ["Cargo.toml"] = "rust",
  ["go.mod"] = "go",
  ["pyproject.toml"] = "python",
  ["requirements.txt"] = "python",
  ["tsconfig.json"] = "typescript",
  ["Dockerfile"] = "docker",
  ["compose.yaml"] = "docker",
  ["compose.yml"] = "docker",
  ["docker-compose.yml"] = "docker",
  ["docker-compose.yaml"] = "docker",
  ["pom.xml"] = "java",
  ["build.zig"] = "zig",
  ["Chart.yaml"] = "helm",
  ["mix.exs"] = "elixir",
  ["Gemfile"] = "ruby",
  ["composer.json"] = "php",
}
local frameworks = {
  vue = "vue",
  react = "web",
  svelte = "svelte",
  astro = "astro",
  next = "web",
  tailwindcss = "web",
  vitest = "test",
  jest = "test",
  pytest = "test",
}
local function add_package(info, dir, recommend)
  local pkg = manifest(dir)
  if has(dir, "package.json") then
    recommend("typescript", "package.json")
  end
  for _, key in ipairs({ "dependencies", "devDependencies" }) do
    if type(pkg[key]) == "table" then
      for name in pairs(pkg[key]) do
        if frameworks[name] then
          recommend(frameworks[name], name)
        end
        if frameworks[name] or name == "prettier" or name == "eslint" or name == "@biomejs/biome" then
          info.tools[name] = true
        end
      end
    end
  end
end

function M.project(buf)
  buf = buf or 0
  local path = vim.api.nvim_buf_get_name(buf)
  local dir = path ~= "" and vim.bo[buf].buftype == "" and vim.fs.dirname(path) or vim.uv.cwd()
  local root = Lumen.root(buf)
  local git = vim.fs.root(dir, ".git")
  local info = { root = root, git_root = git, tools = {}, packs = {}, reasons = {}, trusted = false }
  local function recommend(name, reason)
    if not info.reasons[name] then
      info.packs[#info.packs + 1] = name
      info.reasons[name] = reason
    end
  end
  while dir do
    for name, pack in pairs(markers) do
      if has(dir, name) then
        info.package_root = info.package_root or dir
        recommend(pack, name)
      end
    end
    if has(dir, "package.json") then
      info.package_root = info.package_root or dir
      if not info.package_manager then
        info.package_manager, info.manager_root = M.manager(dir)
      end
      add_package(info, dir, recommend)
    end
    if has(dir, "pnpm-workspace.yaml") or has(dir, "go.work") or manifest(dir).workspaces then
      info.workspace_root = info.workspace_root or dir
    end
    if has(dir, ".venv/pyvenv.cfg") then
      info.venv = info.venv or dir .. "/.venv"
    end
    if has(dir, "pytest.ini") or has(dir, "tests/conftest.py") then
      recommend("test", "pytest")
    end
    if has(dir, ".vscode/launch.json") then
      recommend("dap", ".vscode/launch.json")
    end
    if has(dir, "biome.json") or has(dir, "biome.jsonc") then
      info.tools.biome = true
    end
    if has(dir, ".prettierrc") or has(dir, "prettier.config.js") then
      info.tools.prettier = true
    end
    local parent = vim.fs.dirname(dir)
    if dir == git or dir == parent then
      break
    end
    dir = parent
  end
  info.package_root = info.package_root or root
  info.workspace_root = info.workspace_root or git or info.manager_root or info.package_root
  local project = require("lumen.project")
  info.trusted = project.trusted and project.root() == info.workspace_root
  info.toolchain = vim.tbl_keys(info.tools)
  table.sort(info.toolchain)
  table.sort(info.packs)
  return info
end

local function missing(info)
  local packs = require("lumen.packs")
  local enabled, dismissed = packs.enabled(), packs.state().dismissed
  return vim.tbl_filter(function(name)
    return not enabled[name] and not vim.tbl_contains(dismissed, name) and packs.exists(name)
  end, info.packs)
end

function M.preview(info, names)
  local packs = require("lumen.packs")
  local lines = { info.workspace_root }
  if info.package_manager then
    lines[#lines + 1] = "Scripts use " .. info.package_manager
  end
  if info.venv then
    lines[#lines + 1] = "Python environment " .. info.venv
  end
  if #info.toolchain > 0 then
    lines[#lines + 1] = table.concat(info.toolchain, ", ")
  end
  if info.tools.biome and info.tools.prettier then
    lines[#lines + 1] = "Both Biome and Prettier detected. Check :Lumen why format"
  end
  local visited = {}
  local function describe(name, reason)
    if visited[name] then
      return
    end
    visited[name] = true
    local p = packs.get(name) or {}
    local tools = vim.list_extend(vim.tbl_keys(p.servers or {}), p.tools or {})
    table.sort(tools)
    lines[#lines + 1] = ("+ %s (%s)%s"):format(name, reason, p.plugins and " · restart" or "")
    for label, list in pairs({
      Tools = tools,
      Parsers = p.parsers or {},
      Requires = packs.missing(p),
      Plugins = vim.tbl_map(function(spec)
        return type(spec) == "string" and spec or spec[1]
      end, p.plugins or {}),
    }) do
      if #list > 0 then
        lines[#lines + 1] = "  " .. label .. "  " .. table.concat(list, ", ")
      end
    end
    for _, dep in ipairs(p.extends or {}) do
      describe(dep, "needed by " .. name)
    end
  end
  for _, name in ipairs(names) do
    describe(name, info.reasons[name])
  end
  return lines
end

function M.setup()
  local info = M.project()
  local names = missing(info)
  local packs = require("lumen.packs")
  local lines = M.preview(info, names)
  if #names == 0 then
    lines[#lines + 1] = "No additional packs recommended. Browse with :Lumen packs"
    return Lumen.notify(table.concat(lines, "\n"))
  end
  local cwd = vim.uv.fs_realpath(vim.uv.cwd())
  local root = info.workspace_root
  local choices = { "Enable globally", "Customize in pack picker", "Dismiss" }
  if cwd == root or vim.startswith(cwd, root .. "/") then
    table.insert(choices, 1, "Enable for this project")
  else
    lines[#lines + 1] = "Start Neovim inside this workspace for project-only setup."
  end
  local function choose(choice)
    if choice == "Customize in pack picker" then
      return packs.pick()
    end
    if not choice or choice == "Dismiss" then
      return
    end
    packs.enable_many(names, choice == "Enable for this project" and root or nil)
  end
  -- Keep the complete installation plan readable on small terminals.
  local buf = vim.api.nvim_create_buf(false, true)
  vim.cmd("botright split")
  vim.api.nvim_win_set_buf(0, buf)
  local win = vim.api.nvim_get_current_win()
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  table.insert(lines, 1, "Project setup   ·   Enter to choose scope   ·   q to cancel")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf })
  vim.keymap.set("n", "<CR>", function()
    vim.api.nvim_win_close(win, false)
    vim.ui.select(choices, { prompt = "Enable " .. table.concat(names, ", ") .. "?" }, choose)
  end, { buffer = buf })
end

function M.hint(buf)
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].buftype ~= "" or #vim.api.nvim_list_uis() == 0 then
    return
  end
  local info = M.project(buf)
  local names = missing(info)
  if #names > 0 then
    Lumen.notify(
      "Detected " .. table.concat(names, ", ") .. " · preview setup with :Lumen setup",
      nil,
      { id = "lumen.pack_suggest", timeout = 10000 }
    )
  end
end
return M
