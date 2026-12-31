-- Inspect manifests as data only. No package-manager commands or project code.
local M = {}
local function parent_dir(path)
  local parent = path:match("^(.*)/[^/]+$")
  if parent == "" then
    return "/"
  end
  return parent
end
local function has(dir, name)
  return dir and vim.uv.fs_stat(dir .. "/" .. name) ~= nil
end
local function manifest(dir)
  local path = dir .. "/package.json"
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= "file" or stat.size > 1024 * 1024 then
    return {}
  end
  local file = io.open(path, "rb")
  if not file then
    return {}
  end
  local raw = file:read(1024 * 1024 + 1)
  file:close()
  local ok, parsed = pcall(vim.json.decode, raw or "")
  return ok and type(parsed) == "table" and parsed or {}
end

function M.manager(dir)
  while dir do
    local pkg = manifest(dir)
    local name = type(pkg.packageManager) == "string" and pkg.packageManager:match("^([%a]+)@")
    if name == "npm" or name == "yarn" or name == "bun" or name == "pnpm" then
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
    local parent = parent_dir(dir)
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
          info.tools[name == "@biomejs/biome" and "biome" or name] = true
        end
      end
    end
  end
end

function M.scan(dir, root, git)
  if git == "" then
    git = nil
  end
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
    for _, tool in ipairs({ "prettier", "eslint", "biome", "tsc", "vitest" }) do
      if has(dir, "node_modules/.bin/" .. tool) then
        info.local_tools = info.local_tools or {}
        info.local_tools[tool] = info.local_tools[tool] or dir .. "/node_modules/.bin/" .. tool
        info.tools[tool] = true
      end
    end
    if has(dir, ".venv/pyvenv.cfg") then
      info.venv = info.venv or dir .. "/.venv"
    end
    if has(dir, "pytest.ini") or has(dir, "tests/conftest.py") then
      recommend("test", "pytest")
    end
    if has(dir, ".vscode/launch.json") then
      info.launch_root = info.launch_root or dir
      recommend("dap", ".vscode/launch.json")
    end
    if has(dir, "biome.json") or has(dir, "biome.jsonc") then
      info.tools.biome = true
    end
    if has(dir, ".prettierrc") or has(dir, "prettier.config.js") then
      info.tools.prettier = true
    end
    local parent = parent_dir(dir)
    if dir == git or dir == parent then
      break
    end
    dir = parent
  end
  info.package_root = info.package_root or root
  info.workspace_root = info.workspace_root or git or info.manager_root or info.package_root
  info.toolchain = {}
  for tool in pairs(info.tools) do
    table.insert(info.toolchain, tool)
  end
  table.sort(info.toolchain)
  table.sort(info.packs)
  return info
end
return M
