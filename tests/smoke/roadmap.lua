return function(t)
  local check, wait = t.check, t.wait
  local api = vim.api
  local function temp()
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    return assert(vim.uv.fs_realpath(dir))
  end

  check("roadmap: buffer-only format repair leaves other files alone", function()
    local why = require("lumen.why")
    vim.cmd.edit("lua/lumen/init.lua")
    local prev = vim.g.lumen_autoformat
    vim.g.lumen_autoformat = true
    vim.b.lumen_autoformat = false
    local lines = why.report(0)
    local fix
    for i, line in ipairs(lines) do
      if line:find("format on save") then
        fix = why.fix_at(lines, i)
      end
    end
    api.nvim_feedkeys(vim.keycode((fix:gsub("<leader>", vim.g.mapleader))), "mx", false)
    local ok = vim.g.lumen_autoformat and vim.b.lumen_autoformat ~= false
    vim.g.lumen_autoformat = prev
    vim.b.lumen_autoformat = nil
    assert(ok, fix)
  end)

  check("roadmap: deferred lint stays with each saved buffer", function()
    local lint = require("lint")
    local a, b = api.nvim_create_buf(true, false), api.nvim_create_buf(true, false)
    vim.bo[a].filetype = "lumenprobe"
    vim.bo[b].filetype = "lumenprobe"
    lint.linters_by_ft.lumenprobe = { "lumenprobe" }
    lint.linters.lumenprobe = { cmd = "true" }
    local seen, orig = {}, lint.try_lint
    lint.try_lint = function()
      seen[api.nvim_get_current_buf()] = true
    end
    for _, buf in ipairs({ a, b }) do
      api.nvim_set_current_buf(buf)
      api.nvim_exec_autocmds("BufWritePost", { buffer = buf, group = "lumen_lint" })
    end
    wait(500, function()
      return seen[a] and seen[b]
    end)
    lint.try_lint = orig
    lint.linters_by_ft.lumenprobe = nil
    lint.linters.lumenprobe = nil
    api.nvim_buf_delete(a, { force = true })
    api.nvim_buf_delete(b, { force = true })
    assert(seen[a] and seen[b], vim.inspect(seen))
  end)

  check("roadmap: nested workspace inherits package manager", function()
    local dir = temp()
    vim.fn.mkdir(dir .. "/web")
    vim.fn.writefile({ '{"packageManager":"pnpm@10.0.0","workspaces":["web"]}' }, dir .. "/package.json")
    vim.fn.writefile({}, dir .. "/pnpm-lock.yaml")
    vim.fn.writefile({ '{"scripts":{"build":"tsc"}}' }, dir .. "/web/package.json")
    local buf = vim.fn.bufadd(dir .. "/web/main.ts")
    local tasks = require("lumen.tasks").discover(buf)
    api.nvim_buf_delete(buf, { force = true })
    assert(tasks[1].cmd == "pnpm run build" and tasks[1].cwd == dir .. "/web", vim.inspect(tasks))
  end)

  check("roadmap: watch coalesces saves during a running task", function()
    local tasks, dir = require("lumen.tasks"), temp()
    tasks.watch({ name = "watch", cmd = "echo run >> count; sleep 0.15", cwd = dir })
    for _ = 1, 3 do
      api.nvim_exec_autocmds("BufWritePost", { pattern = dir .. "/file", group = "lumen_task_watch" })
    end
    local done = wait(4000, function()
      return not next(tasks.running)
    end)
    tasks.watch()
    assert(done and #vim.fn.readfile(dir .. "/count") == 2, "expected one trailing run")
  end)

  check("roadmap: pack picker distinguishes both states without color", function()
    local old, markers = Snacks.picker, {}
    Snacks.picker = function(opts)
      for _, on in ipairs({ true, false }) do
        markers[on] = opts.format({ name = "test", desc = "", servers = "", on = on })[1][1]
      end
    end
    local ok, err = pcall(require("lumen.packs").pick)
    Snacks.picker = old
    assert(ok, err)
    assert(markers[true] ~= markers[false], vim.inspect(markers))
  end)

  check("roadmap: tabline close without Snacks", function()
    local buf = api.nvim_create_buf(true, false)
    local old = _G.Snacks
    _G.Snacks = nil
    local ok, err = pcall(LumenTablineClose, buf, 1, "l", "")
    _G.Snacks = old
    local listed = vim.fn.buflisted(buf)
    if api.nvim_buf_is_valid(buf) then
      api.nvim_buf_delete(buf, { force = true })
    end
    assert(ok and listed == 0, tostring(err))
  end)

  local function pack_probe(code)
    local result, out = t.child([[
      vim.env.LUMEN_SELFTEST="1"
      require("lumen.config").remember=false
      local p=require("lumen.packs")
      p.prompt_restart=function()end
      local dir=vim.fn.tempname()
      vim.fn.mkdir(dir,"p")
      local data={}
    ]] .. code .. [[
      io.stdout:write(vim.json.encode(data))
      vim.cmd("qa!")
    ]], nil, nil, nil, true)
    assert(out.code == 0, out.stderr)
    return result
  end
  check("roadmap: live Compose detection upgrades plain yaml only", function()
    local result = pack_probe([[
      vim.cmd.edit(dir.."/compose.yaml")
      vim.bo.ft="yaml"
      p.toggle("docker",true)
      data.ft=vim.bo.ft
    ]])
    assert(result.ft == "yaml.docker-compose", vim.inspect(result))
  end)
  check("roadmap: deferred Rust pack says restart in why", function()
    local result = pack_probe([[
      vim.cmd.edit(dir.."/main.rs")
      p.toggle("rust",true)
      data.text=table.concat(require("lumen.why").report(0)," ")
    ]])
    assert(result.text:lower():find("restart"), result.text)
  end)

  check("roadmap: settings preview, cancel, save and inherit", function()
    local data = pack_probe([[
      local s=require("lumen.settings")
      local cfg=require("lumen.config")
      local function key(k) vim.api.nvim_feedkeys(vim.keycode(k),"mx",false) end
      local accent=cfg.accent
      s.open() key("jl")
      data.preview=cfg.accent~=accent
      key("q")
      vim.wait(100,function() return not require("lumen.remember").preview end)
      data.cancel=cfg.accent==accent and not vim.uv.fs_stat(s.path)
      s.open() key("jjl<CR>")
      data.saved=s.read().high_contrast==true
      s.open() key("jjr<CR>")
      data.reset=s.read().high_contrast==nil
    ]])
    assert(data.preview and data.cancel and data.saved and data.reset, vim.inspect(data))
  end)

  check("roadmap: settings source and text-only chrome survive restart", function()
    local result, out = t.child(
      [[
      local cfg=require("lumen.config")
      cfg.remember=false
      local bar=require("lumen.ui.statusline").render()
      io.stdout:write(vim.json.encode({source=cfg.source("density"),icons=cfg.icons,bar=bar,tab=vim.o.showtabline,
        scroll=Snacks.config.scroll.enabled}))
      vim.cmd("qa!")
    ]],
      nil,
      {
        "--cmd",
        [[lua local d=vim.fn.stdpath("state").."/lumen" vim.fn.mkdir(d,"p") vim.fn.writefile({'{"icons":false,"density":"compact","tabline":"auto","reduced_motion":true}'},d.."/settings.json")]],
      },
      nil,
      true
    )
    assert(
      out.code == 0 and result.source == "managed settings" and result.icons == false and not result.scroll,
      vim.inspect(result) .. out.stderr
    )
    assert(result.bar:find("LumenStl") and not result.bar:find("󰛨"), result.bar)
  end)

  check("roadmap: project plan, nested tools and scoped pack persistence", function()
    local result = pack_probe([[
      vim.fn.mkdir(dir.."/app","p")
      vim.fn.mkdir(dir.."/.git")
      vim.fn.writefile({[=[{"workspaces":["app"],"packageManager":"yarn@4"}]=]},dir.."/package.json")
      vim.fn.writefile({[=[{"devDependencies":{"vue":"3","vitest":"1","prettier":"3"}}]=]},dir.."/app/package.json")
      vim.fn.writefile({},dir.."/biome.json")
      local b=vim.fn.bufadd(dir.."/app/file.vue")
      local info=Lumen.project(b)
      data.nested=info.workspace_root==vim.uv.fs_realpath(dir) and info.package_root==vim.uv.fs_realpath(dir.."/app")
      data.plan=table.concat(require("lumen.detect").preview(info,info.packs)," ")
      p.enable_many({"rust"},vim.uv.cwd(),true)
      local st=p.state()
      data.scoped=p.enabled().rust and vim.tbl_contains(st.projects[vim.uv.cwd()],"rust") and #st.enabled==0
      p.set("rust",false)
      data.disabled=not p.enabled().rust
    ]])
    assert(result.nested and result.scoped and result.disabled, vim.inspect(result))
    for _, name in ipairs({ "yarn", "vue", "vitest", "typescript", "Both Biome and Prettier" }) do
      assert(result.plan:find(name, 1, true), result.plan)
    end
  end)

  check("roadmap: topic reports and stale repair guard", function()
    local result = pack_probe([[
      vim.cmd.edit("lua/lumen/init.lua")
      local why=require("lumen.why")
      local function report(topic) return table.concat(why.report(0,{topic=topic})," ") end
      vim.g.lumen_autoformat=true
      vim.b.lumen_autoformat=false
      local lines,actions=why.report(0,{topic="format"})
      local fix
      for _,action in pairs(actions) do if action.kind=="format" then fix=action end end
      data.format=report("format")
      data.slow=report("slow")
      local disabled,repairs=why.report(0,{topic="eslint"})
      data.server=disabled[2]:find("typescript") and repairs[2].kind=="pack"
      data.wrap=report("wrap")
      data.diagnostics=report("diagnostics")
      vim.keymap.set("n","gd","gg",{desc="Probe global"})
      vim.keymap.set("n","gd","G",{buffer=true,desc="Probe local"})
      data.key=report("gd")
      local win=vim.api.nvim_get_current_win()
      vim.cmd.enew()
      vim.b.lumen_autoformat=false
      why.run(fix,win)
      data.guarded=vim.b.lumen_autoformat==false
      vim.cmd.bprevious()
      why.run(fix,win)
      data.fixed=vim.b.lumen_autoformat==nil and vim.g.lumen_autoformat
    ]])
    assert(result.format:find("Configured by") and not result.format:find("## Linting"), result.format)
    assert(
      result.slow:find("per render")
        and result.wrap:find("Current window")
        and result.diagnostics:find("Diagnostics enabled"),
      vim.inspect(result)
    )
    assert(
      result.server and result.guarded and result.fixed and result.key:find("Probe local.*shadowed.*Probe global"),
      vim.inspect(result)
    )
  end)

  check("roadmap: action palette respects buffer maps and lessons check practice", function()
    local result = pack_probe([[
      local api=vim.api
      vim.keymap.set("n","ga","gg",{desc="Global probe"})
      vim.keymap.set("n","ga","G",{buffer=true,desc="Local probe"})
      local names={}
      vim.ui.select=function(items) for _,item in ipairs(items) do names[#names+1]=item.text end end
      vim.cmd("Lumen actions")
      data.labels=table.concat(names," ")
      vim.cmd("Lumen learn")
      api.nvim_feedkeys(vim.keycode("ww<CR>"),"mx",false)
      data.second=api.nvim_buf_get_lines(0,0,1,false)[1]
      data.scratch=vim.bo.buftype
    ]])
    assert(
      result.labels:find("Local probe")
        and not result.labels:find("Global probe")
        and result.labels:find(":Lumen settings"),
      "incorrect action list"
    )
    assert(result.scratch == "nofile" and result.second:find("Edit"), result.second)
  end)

  check("roadmap: workspace round trip, pins and worktree paths", function()
    local result = pack_probe([[
      local w=require("lumen.workspace")
      local parsed=w.worktrees("worktree /a b\0branch refs/heads/fix/a\0\0worktree /c\0detached\0")
      data.worktrees=#parsed==2 and parsed[1].dir=="/a b" and parsed[1].branch=="fix/a" and not parsed[2].branch
      vim.cmd.edit("lua/lumen/init.lua")
      vim.g.lumen_autoformat=false
      vim.fn.setreg("/","workspacepattern")
      w.run({"pin"})
      w.run({"save"})
      vim.g.lumen_autoformat=true
      vim.fn.setreg("/","changed")
      vim.api.nvim_exec_autocmds("User",{pattern="PersistenceLoadPost"})
      data.toggles=vim.g.lumen_autoformat==false and vim.fn.getreg("/")== "workspacepattern"
      vim.ui.select=function(items) data.pins=items end
      w.run({"pins"})
    ]])
    assert(result.worktrees and result.toggles and result.pins[1]:find("lua/lumen/init.lua"), vim.inspect(result))
  end)

  check("roadmap: cancellation and bounded task history", function()
    local result = pack_probe([[
      local tasks=require("lumen.tasks")
      local history=require("lumen.tasks.history")
      local root=Lumen.root()
      for i=1,31 do history.record(root,{name="run"..i},1,0) end
      tasks.run_background({cmd="exec sleep 5",name="sleep",cwd=dir})
      tasks.cancel(vim.tbl_values(tasks.running)[1])
      data.done=vim.wait(2000,function() return not next(tasks.running) end)
      vim.ui.select=function(items) data.count=#items data.latest=items[1] end
      history.pick()
    ]])
    assert(result.done and result.count == 30 and result.latest:find("cancelled.*sleep"), vim.inspect(result))
  end)

  check("roadmap: profile merge requires approval and preserves the plugin lock", function()
    local result = pack_probe([[
      local profile=require("lumen.profile")
      local s=require("lumen.settings")
      local state=require("lumen.state")
      local lock=require("lazy.core.config").options.lockfile
      local before=state.read(lock)
      state.write(s.path,'{"icons":false}')
      local path=dir.."/profile.json"
      profile.export(path)
      local info=state.read(path)
      data.export=info.settings.icons==false and next(info.plugins)~=nil
      info.settings={density="compact"}
      info.packs={"go"}
      info.plugins={fake="something"}
      info.tasks={{cmd="invalid"}}
      state.write(path,vim.json.encode(info))
      profile.import(path)
      data.preview=vim.bo.buftype=="nofile" and s.read().density==nil and not p.enabled().go
      vim.api.nvim_feedkeys(vim.keycode("<CR>"),"mx",false)
      data.saved=s.read().density=="compact" and s.read().icons==false and p.enabled().go
      data.lock=vim.deep_equal(before,state.read(lock))
    ]])
    assert(result.export and result.preview and result.saved and result.lock, vim.inspect(result))
  end)

  check("roadmap: starter safe mode needs neither plugins nor config", function()
    local result, out = t.child(
      [[
      io.stdout:write(vim.json.encode({clean=not package.loaded.lazy and not _G.Lumen,edit=vim.fn.exists(":LumenConfig")}))
      vim.cmd("qa!")
    ]],
      { ["lua/config/lumen.lua"] = 'error("must not run")' },
      { "--cmd", "let $LUMEN_SAFE='1'" },
      nil,
      true
    )
    assert(out.code == 0 and result.clean and result.edit == 2, vim.inspect(result) .. out.stderr)
  end)

  check("roadmap: stable first install respects user pins and preview is read only", function()
    local result = pack_probe([[
      local config=require("lazy.core.config")
      local lock=require("lazy.manage.lock")
      lock.load()
      local update=require("lumen.update")
      local before=require("lumen.state").read(config.options.lockfile)
      vim.cmd("Lumen update preview")
      data.preview=vim.api.nvim_buf_get_lines(0,0,1,false)[1]:find("Update preview")~=nil
      vim.cmd.close()
      data.same=vim.deep_equal(before,require("lumen.state").read(config.options.lockfile))
      for _,name in ipairs({"blink.cmp","flash.nvim","snacks.nvim"}) do
        config.plugins[name]._.installed=false
        lock.lock[name]=nil
      end
      config.plugins["flash.nvim"].commit="my-pin"
      lock.lock["snacks.nvim"]={commit="existing"}
      vim.api.nvim_exec_autocmds("User",{pattern="LazyInstallPre"})
      data.seed=lock.lock["blink.cmp"].commit==update.vetted()["blink.cmp"].commit
      data.pin=not lock.lock["flash.nvim"] and lock.lock["snacks.nvim"].commit=="existing"
    ]])
    assert(result.preview and result.same and result.seed and result.pin, vim.inspect(result))
  end)
  check("roadmap: cancelling a compound command stops its subprocess", function()
    local data = pack_probe([[
      local tasks=require("lumen.tasks")
      tasks.run_background({name="compound",cmd="sh -c 'touch ready; sleep 0.35; touch leaked'; echo done",cwd=dir})
      data.started=vim.wait(3000,function() return vim.uv.fs_stat(dir.."/ready")~=nil end)
      tasks.cancel(vim.tbl_values(tasks.running)[1])
      data.finished=vim.wait(2000,function() return not next(tasks.running) end)
      vim.wait(500)
      data.leaked=vim.uv.fs_stat(dir.."/leaked")~=nil
    ]])
    assert(data.started and data.finished and data.leaked == false, vim.inspect(data))
  end)

  check("roadmap: corrupt state is preserved and independent changes merge", function()
    local data = pack_probe([[
      local state=require("lumen.state")
      local file=dir.."/data.json"
      state.write(file,"{")
      state.update(file,function(s) s.one=1 end)
      state.update(file,function(s) s.two=2 end)
      data.final=state.read(file)
      data.files=vim.fn.glob(file..".*",false,true)
      data.types=state.strings({"ok",3,vim.NIL,""})
    ]])
    assert(
      data.final.one == 1 and data.final.two == 2 and #data.files == 1 and data.files[1]:find(".invalid-", 1, true),
      vim.inspect(data)
    )
    assert(vim.deep_equal(data.types, { "ok" }))
  end)

  check("roadmap: warm tabline and rename with hundreds of files", function()
    local data = pack_probe([[
      local tab=require("lumen.ui.tabline")
      local last
      for i=1,300 do last=vim.fn.bufadd(dir.."/"..i.."/index.lua") vim.bo[last].buflisted=true end
      vim.api.nvim_set_current_buf(last)
      data.unique=tab.render():find("300/index.lua",1,true)~=nil
      local start=vim.uv.hrtime()
      for _=1,300 do tab.render() end
      data.us=(vim.uv.hrtime()-start)/300000
      vim.api.nvim_buf_set_name(last,dir.."/newname.lua")
      data.new=tab.render():find("newname.lua",1,true)~=nil
    ]])
    assert(data.unique and data.new and data.us < 150 * t.SLOW, vim.inspect(data))
  end)

  check("roadmap: trusted Python workspace selects a local interpreter and respects explicit choices", function()
    local data = pack_probe([[
      dir=vim.uv.fs_realpath(dir)
      vim.fn.mkdir(dir.."/.venv/bin","p")
      vim.fn.writefile({},dir.."/.venv/pyvenv.cfg")
      local path=dir.."/.venv/bin/python"
      vim.fn.writefile({},path)
      vim.fn.setfperm(path,"rwx------")
      local project=require("lumen.project")
      project.path=dir.."/.lumen.lua"
      project.trusted=false
      local cfg={root_dir=dir.."/sub",settings={}}
      local setup=p.get("python").servers.basedpyright.before_init
      setup(nil,cfg)
      data.ignored=not cfg.settings.python
      project.trusted=true
      setup(nil,cfg)
      data.selected=cfg.settings.python.pythonPath==path
      cfg.settings.python.pythonPath="my-python"
      setup(nil,cfg)
      data.preserved=cfg.settings.python.pythonPath=="my-python"
    ]])
    assert(data.ignored and data.selected and data.preserved, vim.inspect(data))
  end)
end
