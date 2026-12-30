local M = {}
local function read(path)
  local f = io.open(path, "r")
  if not f then
    return
  end
  local s = f:read("*a")
  f:close()
  return s
end

local function exists(dir, name)
  return vim.uv.fs_stat(dir .. "/" .. name) ~= nil
end

--- a script name as one shell word: names are free text in package.json & co (`build all`, `a&b`)
---@param name string
local function word(name)
  return name:find("^[%w_.:/@+=,-]+$") and name or vim.fn.shellescape(name)
end

--- JSON with comments (deno.jsonc, tsconfig-style): drop // and /* */ comments outside strings,
--- then trailing commas, so vim.json can read it
---@param s string
function M.strip_jsonc(s)
  local out, i, n, in_str = {}, 1, #s, false
  while i <= n do
    local c = s:sub(i, i)
    if in_str then
      out[#out + 1] = c
      if c == "\\" then
        out[#out + 1] = s:sub(i + 1, i + 1)
        i = i + 1
      elseif c == '"' then
        in_str = false
      end
    elseif c == '"' then
      in_str = true
      out[#out + 1] = c
    elseif s:sub(i, i + 1) == "//" then
      i = (s:find("\n", i, true) or n + 1) - 1
    elseif s:sub(i, i + 1) == "/*" then
      i = (select(2, s:find("*/", i + 2, true)) or n)
    else
      out[#out + 1] = c
    end
    i = i + 1
  end
  return (table.concat(out):gsub(",(%s*[}%]])", "%1"))
end

local function json(path)
  local s = read(path)
  if not s then
    return
  end
  local opts = { luanil = { object = true, array = true } }
  local ok, data = pcall(vim.json.decode, s, opts)
  if not ok then
    ok, data = pcall(vim.json.decode, M.strip_jsonc(s), opts)
  end
  return ok and data or nil
end

---@param buf integer
---@param markers string|string[]
local function find(buf, markers)
  local dir = vim.fs.root(buf, markers)
  return dir and vim.fs.normalize(dir) or nil
end

---@type table<string, fun(dir:string, add:fun(name:string, cmd:string, cwd?:string))>
local providers = {}

providers["package.json"] = function(dir, add)
  local pkg = json(dir .. "/package.json") or {}
  local pm = require("lumen.detect").manager(dir) .. " run"
  local names = vim.tbl_keys(pkg.scripts or {})
  table.sort(names)
  for _, name in ipairs(names) do
    add(name, pm .. " " .. word(name))
  end
end

providers["deno.json"] = function(dir, add)
  local cfg = json(dir .. "/deno.json") or json(dir .. "/deno.jsonc") or {}
  for name in pairs(cfg.tasks or {}) do
    add(name, "deno task " .. word(name))
  end
end

providers["Makefile"] = function(dir, add)
  local seen = {}
  for line in (read(dir .. "/Makefile") or ""):gmatch("[^\n]+") do
    local target = line:match("^([%w][%w_./-]*)%s*:[^=]") or line:match("^([%w][%w_./-]*)%s*:$")
    if target and not seen[target] and not target:find("%.") then
      seen[target] = true
      add(target, "make " .. target)
    end
  end
end

providers["justfile"] = function(dir, add)
  if vim.fn.executable("just") == 0 then
    return
  end
  local out = vim.system({ "just", "--summary" }, { cwd = dir, text = true }):wait(1500)
  for name in (out.stdout or ""):gmatch("%S+") do
    add(name, "just " .. name)
  end
end

providers["Cargo.toml"] = function(_, add)
  for _, t in ipairs({ "build", "run", "test", "check", "clippy", "fmt", "build --release" }) do
    add(t, "cargo " .. t)
  end
end

providers["go.mod"] = function(_, add)
  add("build", "go build ./...")
  add("test", "go test ./...")
  add("run", "go run .")
  add("vet", "go vet ./...")
  add("tidy", "go mod tidy")
end

providers["pyproject.toml"] = function(dir, add)
  local run = exists(dir, "uv.lock") and "uv run " or (exists(dir, "poetry.lock") and "poetry run " or "")
  add("pytest", run .. "pytest")
  add("pytest (last failed)", run .. "pytest --lf")
  if run == "uv run " then
    add("sync", "uv sync")
  end
  local text = read(dir .. "/pyproject.toml") or ""
  local section = text:match("%[project%.scripts%]\n(.-)\n%[") or text:match("%[project%.scripts%]\n(.*)$") or ""
  for name in section:gmatch("\n?([%w_-]+)%s*=") do
    add(name, run .. name)
  end
end

providers["composer.json"] = function(dir, add)
  for name in pairs((json(dir .. "/composer.json") or {}).scripts or {}) do
    add(name, "composer run " .. word(name))
  end
end

providers["mix.exs"] = function(dir, add)
  add("test", "mix test")
  add("compile", "mix compile")
  add("deps.get", "mix deps.get")
  if (read(dir .. "/mix.exs") or ""):find("phoenix") then
    add("phx.server", "mix phx.server")
  end
end

providers["gradlew"] = function(_, add)
  for _, t in ipairs({ "build", "test", "run", "clean" }) do
    add(t, "./gradlew " .. t)
  end
end

providers["pom.xml"] = function(_, add)
  for _, t in ipairs({ "package", "test", "clean install" }) do
    add(t, "mvn " .. t)
  end
end

providers["build.zig"] = function(_, add)
  add("build", "zig build")
  add("test", "zig build test")
  add("run", "zig build run")
end

providers["CMakeLists.txt"] = function(_, add)
  add("configure", "cmake -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON")
  add("build", "cmake --build build")
  add("test", "ctest --test-dir build")
end

providers["compose"] = function(_, add)
  add("up", "docker compose up")
  add("up -d", "docker compose up -d")
  add("down", "docker compose down")
  add("logs", "docker compose logs -f")
end

providers["dotnet"] = function(_, add)
  add("build", "dotnet build")
  add("test", "dotnet test")
  add("run", "dotnet run")
end

-- ${…} variables VS Code tasks use; unknown ones are left as they are
---@param s string
---@param dir string the folder holding .vscode/
local function vscode_vars(s, dir)
  -- the root comes back as a real path (macOS: /var → /private/var): compare like with like
  local name = vim.api.nvim_buf_get_name(0)
  local file = name ~= "" and vim.fs.normalize(vim.uv.fs_realpath(name) or name) or ""
  local vars = {
    workspaceFolder = dir,
    workspaceRoot = dir,
    workspaceFolderBasename = vim.fs.basename(dir),
    cwd = vim.uv.cwd(),
    file = file,
    fileDirname = vim.fs.dirname(file),
    fileBasename = vim.fs.basename(file),
    fileBasenameNoExtension = vim.fn.fnamemodify(file, ":t:r"),
    relativeFile = file:sub(1, #dir + 1) == dir .. "/" and file:sub(#dir + 2) or file,
    pathSeparator = "/",
  }
  return (
    s:gsub("%${([%w:_]+)}", function(name)
      local env = name:match("^env:(.+)$")
      if env then
        return vim.env[env] or ""
      end
      return vars[name]
    end)
  )
end

--- `args` items are strings or { value = "…", quoting = "…" }
---@param args any[]
local function vscode_args(args, dir)
  local out = {}
  for _, a in ipairs(type(args) == "table" and args or {}) do
    local v = vscode_vars(type(a) == "table" and tostring(a.value or "") or tostring(a), dir)
    -- quote what the shell would split or expand, like VS Code does
    out[#out + 1] = v:find("[%s'\"$`\\|&;<>()*?]") and vim.fn.shellescape(v) or v
  end
  return out
end

providers[".vscode"] = function(dir, add)
  local data = json(dir .. "/.vscode/tasks.json") or {}
  local os_key = vim.fn.has("mac") == 1 and "osx" or (vim.fn.has("win32") == 1 and "windows" or "linux")
  for _, t in ipairs(data.tasks or {}) do
    -- platform sections override the task's own fields
    t = vim.tbl_deep_extend("force", t, type(t[os_key]) == "table" and t[os_key] or {})
    local cmd
    if t.type == "npm" and t.script then
      cmd = "npm run " .. word(t.script)
      if t.path then
        t.options = vim.tbl_extend("force", t.options or {}, { cwd = dir .. "/" .. t.path })
      end
    elseif (t.type == "shell" or t.type == "process" or t.type == nil) and type(t.command) == "string" then
      cmd = table.concat(vim.list_extend({ vscode_vars(t.command, dir) }, vscode_args(t.args, dir)), " ")
    end
    local name = t.label or t.script or cmd
    if cmd and name then
      local cwd = type(t.options) == "table" and t.options.cwd
      add(name, cmd, cwd and vim.fs.normalize(vscode_vars(cwd, dir)) or nil)
    end
  end
end

local markers = {
  [".vscode"] = function(name, path)
    -- `path` is the folder holding the item on some Neovim versions, the item itself on others
    local dir = path:find("[/\\]%.vscode$") and path or (path .. "/.vscode")
    return name == ".vscode" and vim.uv.fs_stat(dir .. "/tasks.json") ~= nil
  end,
  ["package.json"] = "package.json",
  ["deno.json"] = { "deno.json", "deno.jsonc" },
  ["Makefile"] = "Makefile",
  ["justfile"] = { "justfile", "Justfile", ".justfile" },
  ["Cargo.toml"] = "Cargo.toml",
  ["go.mod"] = "go.mod",
  ["pyproject.toml"] = "pyproject.toml",
  ["composer.json"] = "composer.json",
  ["mix.exs"] = "mix.exs",
  ["gradlew"] = "gradlew",
  ["pom.xml"] = "pom.xml",
  ["build.zig"] = "build.zig",
  ["CMakeLists.txt"] = "CMakeLists.txt",
  ["compose"] = { "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml" },
  ["dotnet"] = function(name)
    return name:match("%.sln$") or name:match("%.csproj$") or name:match("%.fsproj$")
  end,
}

---@param buf? integer
---@return lumen.Task[]
function M.discover(buf, passive)
  buf = buf or vim.api.nvim_get_current_buf()
  local tasks = {}
  local function collect(source, dir)
    local ok, err = pcall(providers[source], dir, function(name, cmd, cwd)
      tasks[#tasks + 1] = { name = name, cmd = cmd, cwd = cwd or dir, source = source }
    end)
    if not ok then
      Lumen.warn(("tasks: %s provider failed: %s"):format(source, err))
    end
  end
  for source, marker in pairs(markers) do
    local dir = find(buf, marker)
    if dir and not (passive and source == "justfile") then
      collect(source, dir)
    end
  end
  for _, t in ipairs(require("lumen.config").tasks or {}) do
    -- `{ name = "x", command = "…" }` or a plain string would crash the picker later: skip it
    if type(t) == "table" and type(t.cmd) == "string" then
      tasks[#tasks + 1] = { name = t.name or t.cmd, cmd = t.cmd, cwd = t.cwd or Lumen.root(), source = "config" }
    elseif not require("lumen.tasks")._warned_bad then
      require("lumen.tasks")._warned_bad = true
      Lumen.warn(
        'tasks: each entry in `tasks = {}` needs a `cmd` string, e.g. { name = "deploy", cmd = "./deploy.sh" }'
      )
    end
  end
  local project = require("lumen.project")
  for _, t in ipairs(project.tasks()) do
    if type(t) == "table" and type(t.cmd) == "string" then
      local cwd = t.cwd and vim.fs.normalize(t.cwd) or project.root()
      -- relative to the .lumen.lua, not to wherever Neovim was started
      if cwd and not cwd:find("^/") and project.root() then
        cwd = project.root() .. "/" .. cwd
      end
      tasks[#tasks + 1] = { name = t.name or t.cmd, cmd = t.cmd, cwd = cwd or Lumen.root(), source = "project" }
    end
  end
  table.sort(tasks, function(a, b)
    if a.source ~= b.source then
      return a.source < b.source
    end
    return a.name < b.name
  end)
  return tasks
end

return M
