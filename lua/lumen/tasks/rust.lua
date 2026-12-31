-- neotest calls filter_dir from its directory walk. Running a blocking
-- Cargo job there re-enters the event loop inside a fast callback. Resolve
-- metadata in the async root hook and keep the filter free of IO.
return function(adapter)
  local lib = require("neotest.lib")
  local targets = {}
  local wrapped = vim.tbl_extend("force", adapter, {})
  function wrapped.root(dir)
    local root = lib.files.match_root_pattern("Cargo.toml")(dir)
    if not root then
      return
    end
    local code, result = lib.process.run({
      "cargo",
      "metadata",
      "--no-deps",
      "--format-version",
      "1",
      "--manifest-path",
      vim.fs.joinpath(root, "Cargo.toml"),
    }, { stdout = true, stderr = true })
    if code ~= 0 then
      return
    end
    local ok, meta = pcall(vim.json.decode, result.stdout)
    if not ok or not meta.workspace_root then
      return
    end
    targets[meta.workspace_root] = meta.target_directory
    return meta.workspace_root
  end
  function wrapped.filter_dir(name, rel, root)
    return vim.fs.joinpath(root, rel) ~= (targets[root] or vim.fs.joinpath(root, "target"))
  end
  return wrapped
end
