local watch_group

---@param task? lumen.Task the task to watch (default: the project's last task); nil toggles off
return function(M, normalize, task)
  if watch_group then
    vim.api.nvim_del_augroup_by_id(watch_group)
    watch_group = nil
    local was = M.watching
    M.watching = nil
    vim.cmd.redrawstatus()
    if not task then
      return Lumen.notify(("Stopped watching %s"):format(was and was.name or "the task"))
    end
  end
  task = task or M.last()
  if not task then
    return Lumen.warn("No task to watch yet — run one first (<leader>rt)")
  end
  task = normalize(task)
  M.watching = task
  local root = Lumen.root()
  watch_group = vim.api.nvim_create_augroup("lumen_task_watch", { clear = true })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = watch_group,
    callback = function(ev)
      local file = vim.fs.normalize(vim.fn.fnamemodify(ev.match, ":p"))
      if file:sub(1, #task.cwd + 1) ~= task.cwd .. "/" then
        return
      end
      local run = M.running[task.cwd .. "\0" .. task.cmd]
      if run then
        run.pending = task
      else
        M.run_background(task, root)
      end
    end,
  })
  vim.cmd.redrawstatus()
  Lumen.notify(("Watching: `%s` re-runs on every save in %s"):format(task.name, vim.fn.fnamemodify(task.cwd, ":~")))
end
