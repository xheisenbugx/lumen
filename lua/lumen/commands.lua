local packs = require("lumen.packs")

local actions
actions = {
  export = {
    desc = "Save a portable profile",
    run = function(args)
      require("lumen.profile").export(args[1])
    end,
  },
  import = {
    desc = "Preview a portable profile",
    run = function(args)
      require("lumen.profile").import(args[1])
    end,
  },
  safe = {
    desc = "Edit your config in a clean Neovim",
    run = function()
      vim.cmd.tabnew()
      local dir = require("lazy.core.config").plugins.lumen.dir
      local job = vim.fn.jobstart({
        vim.v.progpath,
        "--clean",
        "--cmd",
        "lua dofile(vim.env.LUMEN_RECOVERY).setup()",
        vim.fn.stdpath("config") .. "/lua/config/lumen.lua",
      }, { term = true, env = { LUMEN_RECOVERY = dir .. "/starter/lua/lumen_recovery.lua" } })
      if job <= 0 then
        return Lumen.error("Could not start clean Neovim")
      end
      vim.cmd.startinsert()
    end,
  },
  actions = {
    desc = "Search actions and shortcuts",
    run = function()
      require("lumen.actions").pick(actions)
    end,
  },
  settings = {
    desc = "Edit Lumen settings",
    run = function(args)
      require("lumen.settings").open(args[1])
    end,
  },
  learn = {
    desc = "Practice in a scratch buffer",
    run = function()
      require("lumen.learn").start()
    end,
  },
  welcome = {
    desc = "First steps with Lumen",
    run = function()
      require("lumen.learn").welcome()
    end,
  },
  problems = {
    desc = "Show diagnostics, tests and task errors",
    run = function()
      require("lumen.tasks.history").problems()
    end,
  },
  workspace = {
    desc = "Workspaces, pins and Git worktrees",
    run = function(args)
      require("lumen.workspace").run(args)
    end,
  },
  setup = {
    desc = "Preview project tools and enable packs",
    run = function()
      require("lumen.detect").setup()
    end,
  },
  inspect = {
    desc = "Press a key sequence to inspect a mapping",
    run = function(args)
      local function inspect(key)
        if key and key ~= "" then
          require("lumen.why").show({ topic = key, mode = args[2], inspect = true })
        end
      end
      if args[1] then
        return inspect(args[1])
      end
      if #vim.api.nvim_list_uis() == 0 then
        return vim.ui.input({ prompt = "Key sequence " }, inspect)
      end
      inspect(require("lumen.why.inspect").capture())
    end,
  },
  packs = {
    desc = "Manage language packs",
    run = function(args)
      local sub, name = args[1], args[2]
      if (sub == "enable" or sub == "disable" or sub == "dismiss") and name then
        if not packs.exists(name) then
          return Lumen.error("unknown pack: " .. name)
        end
        if sub == "dismiss" then
          packs.dismiss(name)
          return Lumen.notify(("Lumen won't suggest the `%s` pack again"):format(name))
        end
        return packs.toggle(name, sub == "enable")
      end
      packs.pick()
    end,
  },
  health = {
    desc = "Run :checkhealth lumen",
    run = function()
      vim.cmd("checkhealth lumen")
    end,
  },
  profile = {
    desc = "Startup profile",
    run = function()
      vim.cmd("Lazy profile")
    end,
  },
  update = {
    desc = "Snapshot → update → verify (rollback if broken)",
    run = function(args)
      if args[1] == "preview" then
        return require("lumen.update").preview()
      end
      if args[1] then
        return Lumen.error("Use :Lumen update or :Lumen update preview")
      end
      require("lumen.update").update()
    end,
  },
  rollback = {
    desc = "Restore plugins from an update snapshot",
    run = function()
      require("lumen.update").pick_rollback()
    end,
  },
  doctor = {
    desc = "Deep report: binaries, Mason, root trace, LSP log · `doctor json` copies it for bug reports",
    run = function(args)
      if args[1] == "json" then
        local json = require("lumen.why").json(0)
        local path = vim.fn.stdpath("state") .. "/lumen/doctor.json"
        vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
        vim.fn.writefile({ json }, path)
        pcall(vim.fn.setreg, "+", json)
        vim.fn.setreg('"', json)
        return Lumen.notify("Doctor report copied to the clipboard and saved to " .. vim.fn.fnamemodify(path, ":~"))
      end
      require("lumen.why").show({ deep = true })
    end,
  },
  why = {
    desc = "Explain LSP / format / lint / parser setup for this buffer",
    run = function(args)
      require("lumen.why").show({ topic = args[1], mode = args[2] })
    end,
  },
  tasks = {
    desc = "Run a project task",
    run = function(args)
      if args[1] == "cancel" then
        return require("lumen.tasks").control()
      end
      if args[1] == "history" then
        return require("lumen.tasks.history").pick()
      end
      require("lumen.tasks").pick()
    end,
  },
  theme = {
    desc = "Toggle night / dawn",
    run = function()
      vim.o.background = vim.o.background == "dark" and "light" or "dark"
    end,
  },
  forget = {
    desc = "Forget the colorscheme and toggles you picked (back to your config's)",
    run = function()
      require("lumen.remember").reset()
      Lumen.notify("Forgot your colorscheme and toggles: restart to get your config's back")
    end,
  },
  config = {
    desc = "Edit your config",
    run = function()
      if _G.Snacks then
        return Snacks.picker.files({ cwd = vim.fn.stdpath("config") })
      end
      vim.cmd.edit(vim.fn.stdpath("config") .. "/lua/config/lumen.lua")
    end,
  },
  project = {
    desc = "Edit this project's .lumen.lua (per-project packs, tasks, settings)",
    run = function()
      require("lumen.project").edit()
    end,
  },
  trust = {
    desc = "Trust this project's .lumen.lua and apply it",
    run = function()
      require("lumen.project").trust()
    end,
  },
  news = {
    desc = "What's new in Lumen",
    run = function()
      require("lumen.update").news()
    end,
  },
  keys = {
    desc = "Search all keymaps",
    run = function()
      if _G.Snacks then
        return Snacks.picker.keymaps()
      end
      vim.cmd("map")
    end,
  },
}

-- menu order: everyday things first, maintenance last
local names = {
  "packs",
  "why",
  "doctor",
  "tasks",
  "keys",
  "config",
  "project",
  "trust",
  "theme",
  "forget",
  "health",
  "update",
  "rollback",
  "news",
  "profile",
}
local rest = vim.tbl_filter(function(n)
  return not vim.tbl_contains(names, n)
end, vim.tbl_keys(actions))
table.sort(rest)
names = vim.list_extend(
  vim.tbl_filter(function(n)
    return actions[n] ~= nil
  end, names),
  rest
)

vim.api.nvim_create_user_command("Lumen", function(cmd)
  local args = cmd.fargs
  if #args == 0 then
    local items = vim.tbl_map(function(n)
      return { name = n, desc = actions[n].desc }
    end, names)
    return vim.ui.select(items, {
      prompt = "󰛨 Lumen",
      format_item = function(item)
        return ("%-8s  %s"):format(item.name, item.desc)
      end,
    }, function(item)
      if item then
        actions[item.name].run({})
      end
    end)
  end
  local action = actions[args[1]]
  if not action then
    return Lumen.error("unknown command: " .. args[1])
  end
  action.run(vim.list_slice(args, 2))
end, {
  nargs = "*",
  desc = "Lumen",
  complete = function(_, line)
    local parts = vim.split(line, "%s+", { trimempty = false })
    if #parts == 2 then
      return names
    elseif #parts == 3 and parts[2] == "update" then
      return { "preview" }
    elseif #parts == 3 and (parts[2] == "import" or parts[2] == "export") then
      return vim.fn.getcompletion(parts[3], "file")
    elseif #parts == 3 and parts[2] == "workspace" then
      return { "save", "restore", "pin", "pins", "worktrees", "create", "switch", "open", "searches", "terminals" }
    elseif #parts == 3 and parts[2] == "tasks" then
      return { "cancel", "history" }
    elseif #parts == 3 and parts[2] == "settings" then
      return vim.tbl_map(function(field)
        return field[1]
      end, require("lumen.settings").schema)
    elseif #parts == 3 and parts[2] == "why" then
      return vim.list_extend(
        { "format", "diagnostics", "project", "wrap", "slow", "lsp", "lint", "parser", "pack", "gd" },
        vim.tbl_keys((package.loaded["lumen.lsp"] or {}).servers or {})
      )
    elseif #parts == 3 and parts[2] == "doctor" then
      return { "json" }
    elseif #parts == 3 and parts[2] == "packs" then
      return { "enable", "disable", "dismiss" }
    elseif #parts == 4 and parts[2] == "packs" then
      return packs.available()
    end
    return {}
  end,
})
