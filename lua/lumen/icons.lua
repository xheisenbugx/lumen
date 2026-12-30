if require("lumen.config").icons == false then
  return {
    diagnostics = { Error = "E ", Warn = "W ", Info = "I ", Hint = "H " },
    git = { branch = "", added = "+", changed = "~", removed = "-" },
    misc = {
      modified = "*",
      readonly = "RO",
      lsp = "LSP ",
      recording = "REC ",
      search = "/",
      close = "x",
      cursors = "MC ",
      winbar = ">",
      lumen = "",
    },
  }
end

return {
  diagnostics = {
    Error = " ",
    Warn = " ",
    Info = " ",
    Hint = "󰌶 ",
  },
  git = {
    branch = " ",
    added = "+",
    changed = "~",
    removed = "-",
  },
  misc = {
    modified = "●",
    readonly = "󰌾",
    lsp = "󰒋 ",
    recording = "󰑋 ",
    search = " ",
    close = "󰅖",
    cursors = "󰭊 ",
    winbar = "›",
    lumen = "󰛨 ",
  },
}
