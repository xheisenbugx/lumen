return function(M)
  ---@param opts? {deep?: boolean}
  function M.show(opts)
    local deep = opts and opts.deep
    local origin = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_get_current_buf()
    local lines, actions = M.report(buf, opts)
    table.insert(lines, 2, "_`<CR>` on a line with a → fix runs it · `q` closes_")
    local function on_enter()
      local cmd = actions[vim.api.nvim_win_get_cursor(0)[1] - 1]
      if not cmd then
        return Lumen.notify("no fix on this line")
      end
      vim.cmd.close()
      M.run(cmd, origin)
    end
    if not _G.Snacks then
      -- snacks.nvim disabled: a plain scratch split
      vim.cmd("botright new")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      vim.bo.buftype, vim.bo.bufhidden, vim.bo.modifiable = "nofile", "wipe", false
      vim.bo.filetype = "markdown"
      vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = true, silent = true })
      vim.keymap.set("n", "<cr>", on_enter, { buffer = true, silent = true })
      return
    end
    Snacks.win({
      text = lines,
      ft = "markdown",
      width = deep and 0.75 or 0.6,
      height = math.min(#lines + 2, math.floor(vim.o.lines * 0.8)),
      border = "rounded",
      title = deep and " 󰛨 Lumen doctor " or " 󰛨 Lumen why ",
      title_pos = "center",
      backdrop = false,
      wo = { wrap = true, linebreak = true, conceallevel = 2, spell = false, cursorline = true },
      -- a real markdown filetype so render-markdown draws the report (snacks' `ft` only highlights)
      bo = { filetype = "markdown", modifiable = false },
      keys = { q = "close", ["<esc>"] = "close", ["<cr>"] = on_enter },
    })
  end
end
