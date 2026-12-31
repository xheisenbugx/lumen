<div align="center">

```
██╗     ██╗   ██╗███╗   ███╗███████╗███╗   ██╗
██║     ██║   ██║████╗ ████║██╔════╝████╗  ██║
██║     ██║   ██║██╔████╔██║█████╗  ██╔██╗ ██║
██║     ██║   ██║██║╚██╔╝██║██╔══╝  ██║╚██╗██║
███████╗╚██████╔╝██║ ╚═╝ ██║███████╗██║ ╚████║
╚══════╝ ╚═════╝ ╚═╝     ╚═╝╚══════╝╚═╝  ╚═══╝
```

### light, fast & beautiful

**A native-first Neovim distribution that starts fast, looks like one design, and explains itself.**

[![CI](https://github.com/xheisenbugx/lumen/actions/workflows/ci.yml/badge.svg)](https://github.com/xheisenbugx/lumen/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-f5b85c.svg)](LICENSE)
[![Neovim](https://img.shields.io/badge/Neovim-%E2%89%A5%200.11-57A143?logo=neovim&logoColor=white)](https://neovim.io)
[![Stars](https://img.shields.io/github/stars/xheisenbugx/lumen?style=flat&color=b59df7)](https://github.com/xheisenbugx/lumen/stargazers)

[Install](#install) · [Features](#features) · [Language packs](#language-packs) · [Keymaps](#keymaps) · [Theming](#theming) · [Contributing](#contributing)

<img src="assets/hero.png" alt="The Lumen dashboard: gradient logo, quick actions, recent files and startup time" width="100%">

</div>

---

Lumen is a Neovim distribution for **Neovim 0.11+ (0.12+ recommended)**. It builds on what
Neovim now ships (`vim.lsp.config`, `vim.lsp.enable`, ui2, `:restart`, `winborder`) instead of
carrying compatibility layers, and it brings its own colorscheme, statusline, tabline, winbar and
scrollbar, so the whole editor speaks one visual language.

You use it the way you use LazyVim. Lumen is a lazy.nvim plugin, and your config dir holds a tiny
starter: about 30 lines of `init.lua`, one settings file, and your own plugins.

## Why Lumen

**It's fast.** Historical startup measurements from one machine, median of 15 headless runs
with `--startuptime`. These stop at `NVIM STARTED`. The [readiness probe](#performance)
measures when highlighting, the language server and Git signs attach.

| scenario | LazyVim (with extras) | **Lumen** |
|---|---:|---:|
| `nvim` (empty) | 49 ms | **28 ms** |
| `nvim file.lua` (file startup) | 155 ms | **80 ms** |

It stays fast once you're working. On a 40,000-line file with 5,000 diagnostics, the statusline
renders in about **30 µs**, the scrollbar in about **80 µs**, and a cursor jump with a full redraw
takes about **1.3 ms**. Performance budgets in the test suite keep it that way.

**It's beautiful.** One palette and one warm accent run through the colorscheme, statusline,
tabline, breadcrumbs, scrollbar and folds. The palette is checked against WCAG contrast in CI.

**It explains itself.** `:Lumen why` tells you which pack, parser, servers, formatters and linters
apply to the current buffer, and gives you the command that fixes each problem it finds.
`:Lumen doctor` goes deeper, and `<CR>` on a problem runs its fix.

**It's safe to update.** On the stable channel, `:Lumen update` only moves to plugin versions that
CI tested together with Lumen. It snapshots your versions first, checks that everything still
loads in a separate Neovim, and offers to roll back if it doesn't.

**Your config stays yours.** Everything you change lives in your config dir, never inside Lumen,
so updates can't conflict with your edits.

## How it compares

| | LazyVim | AstroNvim | LunarVim | NvChad | **Lumen** |
|---|---|---|---|---|---|
| Actively maintained | ✅ | ✅ | ❌ | ✅ | ✅ |
| Language support | "extras" (code modules) | community packs (separate repo) | built-in | manual | **declarative packs**: one data table per language |
| Offers the right language setup when you open a file | ❌ | ❌ | ❌ | ❌ | ✅ |
| Default colorscheme | tokyonight | astrotheme | lunar | base46 | **lumen-night / lumen-dawn**, built alongside the UI |
| Statusline | lualine | heirline | lualine | custom | **custom, zero-dependency** |
| Cmdline / messages | noice.nvim | native | native | native | **Neovim's ui2** (`cmdheight=0`, no noice) |
| tmux pane navigation | add a plugin | add a plugin | add a plugin | add a plugin | **built in** |

## Features

<img src="assets/editor.png" alt="Lumen editing a file: breadcrumb winbar, scrollbar marks, buffer tabline and statusline" width="100%">

### Your first five minutes

On the first empty interactive launch, choose a theme, check dependencies, try five shortcuts
or open a project. Revisit the menu with `:Lumen welcome` or `?` on the dashboard.
Practice editing with `:Lumen learn`. Scratch lessons use the same shortcuts as the editor for
sample file and symbol pickers, rename, hunk previews, breakpoints and tests. These exercises
use local examples and simulated tools, so you can practice without configuring a project.
Press Enter to check a solution, `R` to retry and `q` to leave.

Use `<leader>p` for actions, settings, keymaps, commands and project tasks. Buffer mappings win over global
mappings and frequently used actions move up. The palette skips external Just discovery to keep
it responsive. Use `:Lumen tasks` for the complete task list.

Open `:Lumen settings` or jump to a row with `:Lumen settings density`. Search with `/`, change
the value with `h` and `l`, press `d` for the built-in default or `r` to inherit it again.
Colors preview immediately. Press Enter to save and restart to apply, or `q` to discard. Managed preferences live in `stdpath("state")/lumen/settings.json`. They
override `lua/config/lumen.lua`. Spec options and trusted project settings can override them.
Use `:Lumen why accent` to check where a value came from.

### A UI with one design language, and no UI dependencies

- **Statusline.** A mode pill, git branch and diff counts, file icon and path, diagnostics, an LSP
  progress spinner, macro recording, search count, task status and position, on one global line.
- **Tabline.** It lists buffers with file icons and marks the active one with a bar. Duplicate
  filenames get their parent folder added, mouse clicks work (middle-click closes), the active
  buffer always stays visible, and tabpages show on the right.
- **Breadcrumb winbar.** Every split shows `dir › file › Class › method`, built from native LSP
  document symbols and cached per buffer. Click a crumb to jump to it.
- **Scrollbar.** A one-column bar on the right edge shows where you are, with marks for errors,
  warnings, git changes, search matches and cursors. Short files don't get one.
- **Pretty folds.** A folded line keeps its syntax highlighting and shows a `⋯ 23 lines` badge.
- **Dashboard.** The logo in a gradient, quick actions, recent files and startup time.
- **ui2.** Neovim's new message and cmdline UI, for a clean `cmdheight=0` look without noice.

Click a scrollbar mark to jump to its line. The statusline opens branches, diagnostics,
language servers or running task controls when you click the corresponding section.

### The colorscheme

<img src="assets/dawn.png" alt="The lumen-dawn light variant" width="100%">

**lumen-night** is ink-dark surfaces with a single warm amber glow for focus: the cursor line
number, the active tab, picker titles and matches. **lumen-dawn** is its light counterpart. Both
follow `'background'`, so `<leader>ub` flips between them. The scheme covers treesitter, LSP
semantic tokens, diagnostics and every bundled plugin.

Every text color in both variants clears a 4.5:1 contrast ratio against the background (comments
3.5:1, gutter 2.5:1), and the test suite fails if one ever drops below.

**Catppuccin is included** in all four flavours, lazy-loaded so it adds nothing to startup.
**Any other colorscheme works too:** Lumen's statusline, tabline, winbar and folds restyle
themselves from whatever scheme is active.

### Language support that asks before it guesses

<img src="assets/packs.png" alt="The :Lumen packs picker" width="100%">

Each language is a **pack**: one small data file listing parsers, servers, formatters, linters and
any extra plugins. Open a file whose language you haven't enabled and Lumen suggests the matching
pack in a notification (it never grabs the keyboard). Toggle packs in an interactive picker with
`:Lumen packs`. Most packs turn on **in the running editor, without a restart**. A project can
bring its own packs and settings in a trusted `.lumen.lua`. See [Language packs](#language-packs).

- **Native LSP** through `vim.lsp.config` / `vim.lsp.enable`, with inlay hints, LSP folding when the
  server supports it on Neovim 0.12+ (treesitter folds on 0.11 and in files over 10k lines), reference highlights and per-server keymaps. Missing servers install through
  Mason after startup and attach to buffers that are already open.
- **Treesitter** on the `main` branch. Missing parsers install in the background, and buffers get
  highlighting once they're ready.
- **Formatting and linting.** conform.nvim formats on save, with global and per-buffer toggles.
  nvim-lint only runs linters that are installed.
- **Completion** from blink.cmp: a Rust fuzzy matcher, ghost text, signature help and cmdline
  completion.

Use `:Lumen setup` to review detected tools, pack dependencies, install requirements and
restarts. Lumen reads manifests in the background without running project code. The preview
includes local executables, overlapping language servers and competing formatters. Enable the recommendations
globally or for sessions **started inside this workspace**. Project choices are saved locally in
`packs.json`. They grant no trust to `.lumen.lua`. Nested package scripts use the nearest package
manager declaration or lockfile. For a trusted Python project, basedpyright can use a local
`.venv` unless you specified an interpreter.

### `:Lumen why`

<img src="assets/why.png" alt=":Lumen why report for a buffer" width="100%">

`<leader>cw` opens a report for the current buffer: which pack, parser, language servers
(attached or not, and why), formatters, linters and project root apply. Press `<CR>` on a suggested fix to apply
it to the original buffer. For a focused report, try `:Lumen why format`, `:Lumen why diagnostics`,
`:Lumen why project`, `:Lumen why wrap`, `:Lumen why gd` or `:Lumen why slow`. The last one
samples UI render times in your current editor. For a setting like `:Lumen why density`,
press Enter on the suggested action to edit it directly.

Run `:Lumen inspect`, then press a normal-mode shortcut to see its active and shadowed
mappings without invoking it. Escape cancels. For other modes pass a key and mode explicitly,
for example `:Lumen inspect <Tab> i`.

`:Lumen doctor` (`<leader>cD`) is the deep version, for when a language server won't cooperate.
For each server it shows the binary it resolved, the Mason package and whether it is installed,
which root markers were searched and what matched, what the server supports, and its latest
errors from `lsp.log`. `:Lumen doctor json` copies the whole report as JSON, ready to paste into a
bug report or hand to an AI assistant.

### Task runner

`<leader>rt` finds your project's tasks on its own: package.json scripts (npm, pnpm, yarn or bun,
picked from your lockfile), deno, Makefile, justfile, cargo, go, uv/poetry/pytest, composer, mix,
gradle (via `gradlew`), maven, dotnet, zig, cmake and docker compose. In a monorepo it uses the manifest nearest to your
file.

It also reads `.vscode/tasks.json` (shell, process and npm tasks, with `${workspaceFolder}`-style
variables and per-OS fields), so a project's VS Code tasks work as they are.

Run a task in a terminal split, or press `<C-q>` to run it in the background: a spinner shows in
the statusline and errors land in quickfix. `<leader>rr` re-runs the last task for the project, and
`<leader>rw` watches it: it re-runs in the background on every save in its folder. Add your own
with `tasks = {}` in `lua/config/lumen.lua`, or per project in `.lumen.lua`.

### Workspaces and problems

`:Lumen workspace save` records a session, search pattern, formatting and diagnostic display,
terminal directories, window toggles, last test location and loaded DAP breakpoints including
conditions and log messages. `:Lumen workspace searches` recalls up to ten searches saved in
local workspace state. Use `:Lumen workspace pin`
to toggle a favorite and `:Lumen workspace pins` to open one. `:Lumen workspace terminals`
offers a fresh shell in a saved directory. No terminal commands are replayed.

Search sessions with `:Lumen workspace` and preview pins, open files and tracked Git status.
The selection opens in a separate Neovim process in a terminal tab. Use `:Lumen workspace open`
to choose a directory or `:Lumen workspace switch` to open a local branch. Lumen reuses its
existing worktree or asks for a new directory.
`:Lumen workspace worktrees` shows Git worktrees with tracked changes. `:Lumen workspace create`
asks for a new branch and directory. Each checkout starts in its own directory with its own
project choices. Quit the nested editor to return. Sessions use persistence.nvim's usual
directory and branch naming. Switching branches remains explicit.

Use `:Lumen tasks cancel` to stop a background job, `:Lumen tasks history` to see the last 30
runs in this project, and `:Lumen problems` for a live quickfix list of diagnostics, test failures
and the latest background build locations. Selecting a different quickfix list pauses updates.
With the test pack, Shift-click the fold column to run the nearest test or Ctrl-click to debug
it with the dap pack. `<leader>tL` reruns the previous test file. `<leader>tR` returns to the
saved test location after restoring a session. Use `<leader>tw` to watch a test file. Neotest
also watches dependencies it can resolve via Treesitter and an attached language server.
The debugger looks for the nearest `.vscode/launch.json` above the file being edited.

### Safe updates

`:Lumen update` snapshots `lazy-lock.json`, updates plugins and parsers, then verifies that
everything still loads in a separate, clean Neovim. Plugin errors fail the check, and so does any
error Neovim prints along the way (a Lua error in an autocmd, say). If something broke, it offers
to roll back. `:Lumen rollback` restores any of the last 15 snapshots, and brings treesitter parsers
back in line with the nvim-treesitter it restores. When Lumen itself moved, the update shows what's
new (`:Lumen news` any time).

Use `:Lumen update preview` for an offline comparison with the lock shipped by your installed
Lumen. Updating Lumen itself may bring newer targets. On stable, fresh installs fill missing
pins from the vetted lock. Existing pins and explicit user versions take precedence.

`:Lumen export [path]` saves managed preferences, enabled pack names and an inventory of plugin
and Mason versions. The default is `stdpath("state")/lumen/profile.json`. `:Lumen import [path]`
previews the merge. Enter enables the listed packs globally and merges preferences. Press `q`
to cancel. Profiles carry no Lua, tasks or trust decisions.

To reproduce versions, enable missing packs first, restart and reopen the profile. Press `v`
and confirm to install eligible plugin revisions and Mason tool versions. Only do this with
profiles you trust. Installation can run third-party code. Local plugins and explicit user pins
are skipped. Lumen snapshots the plugin lock before switching revisions. Mason installs are
separate and are outside plugin rollback.

`:Lumen safe` opens your settings in a clean editor tab. If startup itself is broken, the new
starter accepts `LUMEN_SAFE=1 nvim` (keep your usual `NVIM_APPNAME`). Run `:LumenConfig` there
to edit settings or `:LumenRollback` to choose a snapshot. This recovery path uses the standard
lazy.nvim directories, requires clean Git checkouts for revisions that change and saves a
backup of the lockfile. Missing plugins stay pinned for the next install. Restart normally and
run `:TSUpdate` after recovery. Existing users can copy [the recovery helper](starter/lua/lumen_recovery.lua)
into their config's `lua/` directory and apply the safe-mode block from [the starter](starter/init.lua).
If the starter itself has a syntax error, use `nvim --clean` to edit it directly.

**Update channels.** With the default `update_channel = "stable"`, plugins Lumen ships move to
the exact versions in `lumen-lock.json`. A nightly CI job publishes that file only after the newest
version of every plugin, with all 46 packs enabled, has loaded cleanly and passed the test suite
on both stable and nightly Neovim. Plugins you added yourself still update to latest. Set
`update_channel = "latest"` to move everything to the newest versions instead. Plain
`:Lazy update` always updates to latest.

### And the rest

- **Picker and explorer** from snacks.nvim: frecency-ranked files, grep, LSP, git, undo and more.
  Press `<a-c>` in any picker to switch between the project root and the cwd.
- **Native multicursor (Neovim 0.13+).** Lumen styles Neovim's built-in `Q` cursors, shows an
  `N cursors` counter in the statusline, and adds `<leader>mw` to put a cursor on every match of
  the word or selection.
- **tmux navigation built in.** `<C-h/j/k/l>` moves between windows, then on to tmux panes.
- **Diagnostics your way.** `<leader>uv` cycles between virtual text, virtual lines for the current
  line only, and signs only.
- **Project root detection.** LSP workspace first, then root markers, then the cwd, cached per buffer.
- **Familiar editing tools:** flash, mini.surround, mini.ai, mini.pairs, oil, gitsigns, trouble,
  todo-comments, grug-far (search & replace), persistence sessions and which-key.

<details>
<summary><b>Watch the tour</b></summary>
<br>

<img src="assets/demo.gif" alt="A short tour of Lumen" width="100%">

</details>

## Install

**Requirements:** Neovim ≥ 0.11 (0.12+ recommended), `git`, `rg`, a C compiler, the
[`tree-sitter` CLI](https://github.com/tree-sitter/tree-sitter), and a [Nerd Font](https://www.nerdfonts.com).
Optional: `fd`, `lazygit`, `node`.

```sh
# one-liner (backs up any existing ~/.config/nvim to ~/.config/nvim.bak-<timestamp>)
curl -fsSL https://raw.githubusercontent.com/xheisenbugx/lumen/main/install.sh | bash
```

Want to try it without touching your current setup? Install it side by side:

```sh
curl -fsSL https://raw.githubusercontent.com/xheisenbugx/lumen/main/install.sh | bash -s -- --appname lumen
NVIM_APPNAME=lumen nvim
```

The first launch installs the plugins (in lazy.nvim's window; press `q` when it's done) and the
treesitter parsers in the background. Language servers install through Mason the first time you
open a file that needs them. Progress shows as notifications. After that, run `:checkhealth lumen`.
The installer also warns you right away if `rg`, the `tree-sitter` CLI or a C compiler is missing.

| flag | what it does |
|---|---|
| `--appname <name>` | install to `~/.config/<name>` and run it with `NVIM_APPNAME=<name> nvim` |
| `--fresh` | also back up the app's data, state and cache dirs, for a clean switch from another distro |
| `--repo owner/name` | load Lumen from a fork |
| `--dev` | load Lumen from the local checkout the script lives in (for contributors) |
| `--help` | show the usage |

The installer never deletes anything. Existing directories (and symlinks) are moved to
`<dir>.bak-<timestamp>`.

<details>
<summary><b>Manual install (LazyVim-style)</b></summary>
<br>

Bootstrap lazy.nvim as usual, then point it at Lumen and your own plugins. This is the core of
the starter's `init.lua`:

```lua
require("lazy").setup({
  spec = {
    { "xheisenbugx/lumen", name = "lumen", import = "lumen.plugins" },
    { import = "plugins" },
  },
})
```

Copy [`starter/`](starter) for the full file, settings template and plugin example.

</details>

## Your config is tiny

```
~/.config/nvim/
├── init.lua               bootstrap: lazy.nvim + Lumen (≈30 lines, rarely touched)
├── lazy-lock.json         your plugin versions
└── lua/
    ├── lumen_recovery.lua safe-mode commands
    ├── config/lumen.lua   settings: theme, accent, packs, toggles
    └── plugins/           your extra plugins & overrides
```

Lumen itself lives with your other plugins and updates through lazy.nvim.

## Configuration

| file | what goes there |
|---|---|
| `lua/config/lumen.lua` | Lumen settings. Every key is optional. |
| `lua/plugins/*.lua` | lazy.nvim specs. Add plugins, override Lumen's (`opts` are deep-merged), or disable one with `enabled = false`. |
| `lua/config/options.lua` | Vim options, loaded right after Lumen's (LazyVim convention). |
| `lua/config/keymaps.lua` · `autocmds.lua` | Your mappings and autocmds, loaded after Lumen's so yours win. |
| `.lumen.lua` in a project | Per-project packs, tasks and settings, once you trust it. See [Per-project settings](#per-project-settings). |

A typical `lua/config/lumen.lua`:

```lua
return {
  colorscheme = "lumen",   -- "lumen-night", "lumen-dawn", "catppuccin", or any installed scheme
  accent = "amber",        -- amber orange red rose violet blue sky cyan teal green yellow, or "#rrggbb"
  packs = { "lua", "json", "yaml", "toml", "markdown", "bash" },

  format_on_save = true,
  winbar = true,           -- breadcrumbs per window
  scrollbar = true,        -- right-edge bar with diagnostic / git / search marks
  diagnostics = "text",    -- "text" | "lines" | "signs"  (cycle live with <leader>uv)
  tmux_navigation = true,

  tasks = { { name = "deploy", cmd = "./scripts/deploy.sh" } },
}
```

<details>
<summary><b>All settings and defaults</b></summary>
<br>

| key | default | |
|---|---|---|
| `colorscheme` | `"lumen"` | `"lumen"` follows `'background'`; pin `"lumen-night"` / `"lumen-dawn"`, or use any scheme |
| `transparent` | `false` | transparent background |
| `italics` | `true` | italic comments and keywords |
| `accent` | `"amber"` | the focus glow: a palette name or `"#rrggbb"` |
| `colors` | `{}` | palette overrides per variant, e.g. `{ night = { bg = "#000000" } }` |
| `on_highlights` | `nil` | `function(hl, palette)` to tweak any highlight |
| `winbar` | `true` | per-window breadcrumbs from LSP symbols |
| `scrollbar` | `true` | right-edge scrollbar with diagnostic / git / search / cursor marks |
| `tasks` | `{}` | extra tasks: `{ { name = "deploy", cmd = "./deploy.sh" } }`; `cwd` is optional (default: the project root) |
| `diagnostics` | `"text"` | `"text"` \| `"lines"` (current line) \| `"signs"` |
| `packs` | `{ "lua", "json", "yaml", "toml", "markdown", "bash" }` | language packs to enable |
| `suggest_packs` | `true` | suggest a pack (in a notification) when you open a filetype it supports |
| `auto_install_parsers` | `true` | install missing treesitter parsers on demand |
| `format_on_save` | `true` | |
| `update_channel` | `"stable"` | `"stable"`: CI-tested plugin versions · `"latest"`: newest of everything |
| `inlay_hints` | `true` | |
| `remember` | `true` | keep the colorscheme, `<leader>u` toggles and diagnostics display you pick across restarts |
| `statusline` | `true` | Lumen's statusline |
| `tabline` | `true` | set to `"auto"` to hide for a single file |
| `density` | `"balanced"` | `"compact"`, `"balanced"` or `"spacious"` |
| `icons` | `true` | set false for plain text in Lumen's main UI |
| `high_contrast` | `false` | stronger comments, gutters and borders |
| `reduced_motion` | `false` | disable animated scrolling and Snacks transitions |
| `onboarding` | `true` | offer the welcome menu on first launch with no files |
| `suggest_project` | `true` | show a project setup hint on first file open |
| `ui2` | `true` | Neovim's message/cmdline UI (0.12+), `cmdheight=0` |
| `smooth_scroll` | `true` | |
| `leader` / `localleader` | `" "` / `"\\"` | |
| `tmux_navigation` | `true` | `<C-h/j/k/l>` continues into tmux panes |

The source of truth is [`lua/lumen/config.lua`](lua/lumen/config.lua).

</details>

Settings other than `packs`, `leader`, `localleader` and `ui2` (needed before any plugin loads) can also be passed
as spec opts, from any file in `lua/plugins/`:

```lua
return {
  { "lumen", opts = { accent = "violet" } },
  { "folke/snacks.nvim", opts = { scroll = { enabled = false } } }, -- tweak a bundled plugin
  { "stevearc/oil.nvim", enabled = false },                         -- or turn one off
}
```

### Per-project settings

Put a `.lumen.lua` in a project (Lumen looks for it from the directory you start Neovim in, and
upward). It returns a table like `lua/config/lumen.lua`:

```lua
return {
  packs = { "go" },                                                  -- added to your packs, here only
  tasks = { { name = "e2e", cmd = "make e2e", cwd = "web" } },       -- cwd is relative to this file
  format_on_save = false,                                            -- any other setting overrides yours
}
```

It's code that comes with the project, so Lumen only runs it once you trust it, through Neovim's
own trust database (the one `:trust` uses). Startup never prompts: an untrusted or edited file gets
a notification. `:Lumen project` opens the file for review, and `:Lumen trust` trusts it and applies
it right away. `leader`, `localleader`, `ui2` and `update_channel` can't be set per project.

## Language packs

A pack is one file that lists what a language needs:

```lua
-- lua/lumen/packs/python.lua (simplified)
return {
  ft = { "python" },
  requires = { { "python3", "python" } }, -- toolchains Mason can't install (a list = any of them)
  parsers = { "python" },
  servers = { basedpyright = {}, ruff = {} },
  formatters = { python = { "ruff_organize_imports", "ruff_format" } },
}
```

The other fields are `tools` (extra Mason packages), `linters`, `formatter_opts`, `plugins` (extra
lazy.nvim specs), `setup` (a function run when the pack is enabled) and `extends` (packs enabled
along with this one: `vue` and `astro` extend `typescript`). Missing `requires` show up in
`:checkhealth lumen`, `:Lumen why` and the pack suggestion, instead of as a confusing server failure.

There are **46 packs**, and all of them are optional. Only `lua`, `json`, `yaml`, `toml`, `markdown` and `bash` are on by default:

| group | packs |
|---|---|
| Languages | `bash` `clojure` `cmake` `cpp` `dart` `dotnet` (C#/F#) `elixir` `gleam` `go` `graphql` `haskell` `java` `kotlin` `lua` `nix` `ocaml` `php` `prisma` `proto` `python` `ruby` `rust` `scala` `sql` (with the [sqmeow](https://github.com/2giosangmitom/sqmeow.nvim) database client) `swift` `typescript` `zig` |
| Web | `web` (html/css/tailwind) `vue` `svelte` `astro` |
| Docs & notes | `markdown` `org` ([org.nvim](https://github.com/xheisenbugx/org.nvim): Emacs Org mode with agenda, capture and clocking) `tex` `typst` `json` `yaml` `toml` |
| Infrastructure | `docker` `helm` `terraform` |
| Tools | `ai` (Copilot + sidekick) `dap` (debugging) `test` (neotest) `git` (GitHub issues & PRs via octo) `yazi` |

`dap` and `test` read your other packs. Enabling `python` plus `dap` installs debugpy, and
enabling `typescript` plus `test` sets up the jest and vitest adapters.

`sql`: open the drawer with `<leader>Dd`, add a connection with `<leader>Da` (or `A` in the
drawer), press `<cr>` on it to connect and `u` to query it. `<leader>Ds` opens a scratchpad where
`<cr>` runs the statement under the cursor; in a `.sql` file use `:Sqmeow execute`. The engine
binary downloads when the plugin installs.

`org`: notes live in `~/org` (agenda: `~/org/**/*.org`, capture: `~/org/refile.org`). To move
them, override all three paths from a file in `lua/plugins/`:

```lua
{ "xheisenbugx/org.nvim", opts = {
  org_directory = "~/notes",
  agenda_files = { "~/notes/**/*.org" },
  default_notes_file = "~/notes/refile.org",
} }
```

Ways to enable a pack:

- `:Lumen packs` opens the picker. Press enter to toggle.
- `:Lumen packs enable rust` from the command line.
- Add it to `packs = {}` in `lua/config/lumen.lua`, or to a project's `.lumen.lua`.
- Open a file of that type: Lumen suggests the pack. `:Lumen packs dismiss <name>` stops the suggestion.

A pack that only sets up servers, parsers, Mason tools, formatters and linters takes effect right
away. One that adds plugins, and disabling a pack, need a restart, which Lumen offers.

To write your own, drop a file in `lua/lumen/packs/` in your config dir and it shows up in the list. The test suite
checks that every pack is well-formed and that every parser, server, Mason package, formatter and
linter it references actually resolves.

## Keymaps

`<leader>` is space. Press it and wait, and which-key lists everything. The layout is close to
LazyVim's, so your muscle memory carries over.

| key | action | key | action |
|---|---|---|---|
| `<leader><space>` | smart file finder | `<leader>/` | grep (root) |
| `<leader>,` | buffers | `<leader>e` | explorer |
| `gd` `gr` `gI` `gy` | definition / refs / impl / type | `K` / `gK` | hover / signature |
| `<leader>ca` / `cr` / `cf` | code action / rename / format | `<leader>cw` | why? (buffer setup report) |
| `<leader>rt` / `rr` | pick task / re-run last | `<leader>gg` | lazygit |
| `s` / `S` | flash jump / treesitter | `<C-h/j/k/l>` | windows, then tmux panes |
| `<leader>uC` | colorschemes (live preview) | `<leader>ub` | night / dawn |
| `<leader>uv` | cycle diagnostics display | `<leader>mw` | cursors on every match |
| `<C-/>` | terminal (toggle, per project) | `<leader>L` | Lumen menu |
| `<leader>p` | search actions | `<leader>tL` | rerun previous test file (test pack) |

<details>
<summary><b>More keymaps</b></summary>
<br>

**Find & search**

| key | action | key | action |
|---|---|---|---|
| `<leader><space>` | files (smart) | `<leader>/` | grep (root) |
| `<leader>,` | buffers | `<leader>:` | command history |
| `<leader>e` / `E` | explorer (root / cwd; yazi with the `yazi` pack) | `-` | oil (edit dir as buffer) |
| `<leader>ff` / `fF` | files (root / cwd) | `<leader>fg` | git files |
| `<leader>fr` / `fR` | recent (all / cwd) | `<leader>fb` | buffers |
| `<leader>fc` | config files | `<leader>fp` | projects |
| `<leader>fn` | new file | `<leader>.` / `S` | scratch buffer / select scratch |
| `<leader>sg` / `sG` | grep (root / cwd) | `<leader>sw` | word / selection |
| `<leader>sb` / `sB` | buffer lines / grep open buffers | `<leader>sr` | search & replace |
| `<leader>ss` / `sS` | symbols / workspace symbols | `<leader>sd` / `sD` | diagnostics / buffer diagnostics |
| `<leader>sh` / `sH` | help / highlights | `<leader>sk` | keymaps |
| `<leader>sj` / `sm` | jumps / marks | `<leader>su` | undo history |
| `<leader>sq` / `sl` | quickfix / location list | `<leader>sR` | resume last picker |
| `<leader>st` | todos | `<leader>sp` | plugin specs |
| `<leader>n` | notification history | `<leader>?` | buffer keymaps (which-key) |

**Code & LSP**

| key | action | key | action |
|---|---|---|---|
| `gd` / `gD` | definition / declaration | `gr` | references |
| `gI` / `gy` | implementation / type definition | `gai` / `gao` | incoming / outgoing calls |
| `K` / `gK` | hover / signature help | `<C-k>` (insert) | signature help |
| `<leader>ca` | code action | `<leader>cr` | rename symbol |
| `<leader>cf` | format | `<leader>cR` | rename file (LSP-aware) |
| `<leader>cc` | run codelens | `<leader>cl` | LSP info |
| `<leader>cd` | line diagnostics | `<leader>cw` / `cD` | why? / doctor (buffer setup report) |
| `<leader>cs` / `cS` | symbols outline / LSP refs (Trouble) | `<leader>cm` | Mason |
| `]d` `[d` | next / prev diagnostic | `]e` `[e` / `]w` `[w` | errors / warnings |
| `<leader>xx` / `xX` | diagnostics / buffer diagnostics (Trouble) | `<leader>xQ` / `xL` | quickfix / location list (Trouble) |
| `<leader>xt` | todos (Trouble) | | |

**Git**

| key | action | key | action |
|---|---|---|---|
| `<leader>gg` | lazygit | `<leader>gs` | status |
| `<leader>gl` / `gL` | log / line history | `<leader>gf` | file history |
| `<leader>gb` | branches | `<leader>gB` | open in browser |
| `<leader>gd` | diff (hunks) | `<leader>gS` | stash |
| `]h` `[h` | next / prev hunk | `<leader>gh*` | hunk actions |

**Tasks, editing & multicursor (cursors need Neovim 0.13+)**

| key | action | key | action |
|---|---|---|---|
| `<leader>rt` | run task | `<leader>rr` / `rq` | re-run last / re-run into quickfix |
| `<leader>rw` | watch: re-run last task on save | | |
| `s` / `S` | flash / flash treesitter | `gsa` `gsd` `gsr` | add / delete / replace surrounding |
| `<A-j>` / `<A-k>` | move line(s) | `gco` / `gcO` | add comment below / above |
| `<C-s>` | save | `<esc>` | escape & clear search |
| `Q` / `<leader>ma` | toggle cursor here | `<leader>mw` | cursors on every match |
| `<leader>mc` / `mr` | clear / restore cursors | `<leader>mf` | toggle follow mode |

**Toggles (`<leader>u`)**

| key | toggle | key | toggle |
|---|---|---|---|
| `uf` / `uF` | format on save (global / buffer) | `ub` | dark background (night / dawn) |
| `uw` | wrap | `us` | spelling |
| `ul` / `uL` | line numbers / relative | `ud` | diagnostics |
| `uv` | diagnostics display | `uh` | inlay hints |
| `uT` | treesitter | `ug` | indent guides |
| `uc` | conceal | `uS` | smooth scroll |
| `uD` | dim | `uz` / `uZ` | zen / zoom |
| `uC` | colorschemes | `un` | dismiss notifications |
| `up` | auto pairs | `uG` / `uB` | git signs / inline blame |

Lumen remembers the toggles you flip, the colorscheme (`uC`, `ub`) and the diagnostics display across
restarts. Flip wrap or spelling in a filetype that sets its own (markdown, text, gitcommit) and it's
remembered for that filetype. Zen, zoom, dim, treesitter and the per-buffer format toggle are left out. A remembered choice
gives way when you change that setting in your config, and `:Lumen forget` drops them all
(`remember = false` turns it off).

**Windows, buffers, tabs & sessions**

| key | action | key | action |
|---|---|---|---|
| `<C-h/j/k/l>` | windows, then tmux panes | `<C-arrows>` | resize |
| `<leader>-` / `\|` | split below / right | `<leader>wd` | close window |
| `<S-h>` `<S-l>` / `[b` `]b` | prev / next buffer | `<leader>bb` | alternate buffer |
| `<leader>bd` / `bo` / `bD` | delete / others / buffer & window | `<leader><tab>*` | tab pages |
| `<leader>qs` / `ql` / `qS` | restore / last / select session | `<leader>qd` | don't save session |
| `<leader>qr` | restart Neovim (0.12+) | `<leader>qq` | quit all |
| `<C-/>` | terminal: opens the project's, hides the shown one from any window | `<leader>l` / `L` | Lazy / Lumen menu |

**Packs:** `dap` adds `<leader>d*` and `F5` `F10` `F11`, `test` adds `<leader>t*`, `ai` adds
`<leader>a*` (and `<Tab>` accepts a Copilot suggestion in insert mode), `git` adds Octo issues / PRs / review,
`yazi` takes over `<leader>e` / `E` (yazi at the root / cwd, the Snacks explorer is turned off) and adds
`<leader>y` (yazi at the current file), `sql` adds the `<leader>D*` database keys (drawer, connections, scratchpads,
query history), and `org` brings org.nvim's own `<leader>o*` keys (agenda, capture, clocking).

Search everything live with `<leader>sk` or `:Lumen keys`.

</details>

## Commands

| command | |
|---|---|
| `:Lumen` | menu |
| `:Lumen welcome` · `:Lumen learn` | get started or practice |
| `:Lumen actions` · `:Lumen inspect [key] [mode]` | search actions or inspect a key |
| `:Lumen settings` · `:Lumen setup` | edit preferences or preview project tools |
| `:Lumen workspace` | sessions, pins, terminal directories and Git worktrees |
| `:Lumen problems` · `:Lumen tasks history` · `:Lumen tasks cancel` | review errors and manage runs |
| `:Lumen export [path]` · `:Lumen import [path]` | share a profile |
| `:Lumen safe` · `:Lumen update preview` | clean editor or offline update preview |
| `:Lumen packs [enable\|disable\|dismiss <name>]` | manage language packs |
| `:Lumen why` | explain this buffer's LSP / format / lint / parser setup (`<CR>` runs a fix) |
| `:Lumen doctor [json]` | deep report: binaries, Mason, root trace, capabilities, LSP log · `json` copies it |
| `:Lumen tasks` | run a project task |
| `:Lumen update` | snapshot → update (stable or latest channel) → verify → offer rollback |
| `:Lumen rollback` | restore plugins from a snapshot |
| `:Lumen news` | what's new in Lumen |
| `:Lumen project` | edit this project's `.lumen.lua` |
| `:Lumen trust` | trust this project's `.lumen.lua` and apply it |
| `:Lumen theme` | toggle night / dawn |
| `:Lumen forget` | forget the colorscheme and toggles you picked (back to your config's) |
| `:Lumen config` | edit your config |
| `:Lumen keys` | search all keymaps |
| `:Lumen profile` | startup profile |
| `:Lumen health` | `:checkhealth lumen` |

`:help lumen` has the same reference offline.

## Theming

**Pick an accent.** One setting recolors every point of focus across the UI:

```lua
accent = "violet", -- amber orange red rose violet blue sky cyan teal green yellow, or "#rrggbb"
```

**Override the palette** per variant, or **tweak any highlight**:

```lua
colors = { night = { bg = "#0b0d12" } },
on_highlights = function(hl, p)
  hl.Comment = { fg = p.teal, italic = true }
end,
```

**Use Catppuccin.** Set `colorscheme = "catppuccin"` (latte or mocha, following `'background'`),
or pin `catppuccin-latte`, `-frappe`, `-macchiato` or `-mocha`. Its plugin integrations are
detected automatically.

**Use anything else.** Install any colorscheme and select it. Lumen maps Catppuccin exactly and
derives colors for every other scheme, so the statusline, tabline, winbar and folds always match.
`accent` still applies if you set it. Browse them all with live preview in `<leader>uC`.

## Performance

Measure startup and readiness on your own machine after the sandbox tools have installed.

```sh
./scripts/bench.sh 15   # median startup over N runs (default 10)
BENCH_READY=1 ./scripts/bench.sh 15   # also time one file from --cmd to each attachment
BENCH_EDIT=1 ./scripts/bench.sh 15    # completion, a second project, typing, search and buffer switching
```

The editing probe requests a buffer completion, measures edits with 3,000 diagnostics and
times the first chunk of search marks. It also reports the Lua heap change after 1,000 switches
among 125 buffers. These headless measurements exclude terminal display latency.
Use `:Lumen profile` inside the editor to inspect plugin loading.

The headless test suite also holds the UI to budgets on a 20,000-line buffer with 3,000
diagnostics (statusline and tabline under 150 µs, scrollbar under 1 ms), so a slow change fails
CI instead of reaching you.

## Contributing

Contributions are welcome. Read [AGENTS.md](AGENTS.md) for the project's conventions, then:

```sh
git clone https://github.com/xheisenbugx/lumen && cd lumen
./install.sh --dev --appname lumen-dev   # run Lumen from your checkout
./scripts/test.sh                        # headless smoke suite in an isolated sandbox
./scripts/test.sh tasks                  # only the checks whose name contains "tasks"
./scripts/bench.sh                       # startup benchmark
./scripts/integration.sh                 # real servers, pytest and debugpy in .tests/integration
stylua .                                 # format
```

`scripts/test.sh` runs the real starter, loading Lumen from your checkout, in a sandbox under
`.tests/` (the first run installs everything). It covers the colorscheme and both variants,
accent and `on_highlights`, Catppuccin adaptation, the statusline, tabline, winbar, scrollbar and
folds, LSP attach, task discovery, `:Lumen why`, update verification, pack integrity, performance
budgets, WCAG contrast, and a clean startup with no errors. The checks live in `tests/smoke/`, one
file per area. CI runs them on Neovim 0.11.5, stable and nightly on Linux, and stable on macOS, plus a
`stylua --check` and a loose startup-time budget.

The integration script needs Node, Python with venv, Go, Rust with Cargo, a C compiler and the
Tree-sitter CLI. It downloads plugins, parsers, Mason packages, pytest and debugpy into a
separate sandbox. It checks language server roots and highlighting for TypeScript, Vue, Go,
Rust and Python. It watches pytest as an imported value breaks and recovers, then stops at a
Python breakpoint using a discovered launch file. The stable channel runs these same checks
against the candidate plugin lock before publication.

<details>
<summary><b>Repository layout</b></summary>
<br>

```
lua/lumen/
  plugins/init.lua       first spec lazy.nvim reads: settings, options, LazyFile, the `lumen` plugin
  plugins/*.lua          core plugin specs (+ packs.lua: specs for enabled packs)
  init.lua               init() at spec time · setup() as the plugin's config
  config.lua             defaults, merged with your lua/config/lumen.lua
  options.lua keymaps.lua autocmds.lua commands.lua health.lua
  lsp.lua diagnostics.lua treesitter.lua
  update.lua update/                  channels, snapshots, verification, rollback and news
  settings.lua state.lua profile.lua   managed preferences, state transactions and portable profiles
  actions.lua learn.lua                palette, welcome and practice buffers
  detect.lua detect/ workspace.lua     project discovery, sessions and worktrees
  tasks.lua tasks/                     runner, task providers, picker and history
  why.lua why/                         reports, repairs and focused queries
  packs.lua pack/        pack registry, state, resolution, picker and runtime
  packs/*.lua            language pack definitions
  project.lua            per-project .lumen.lua (trusted via Neovim's trust database)
  colors/                palettes, highlight groups, any-colorscheme adapter
  ui/                    statusline, tabline, winbar, scrollbar, folds
  util/                  root detection, helpers (global `Lumen`)
colors/                  :colorscheme lumen | lumen-night | lumen-dawn
doc/lumen.txt            :help lumen
NEWS.md                  what changed, shown after :Lumen update
starter/                 the template install.sh copies into your config dir
tests/ scripts/          smoke tests (tests/smoke/<area>.lua) + benchmarks, run against the real starter
```

</details>

## Credits

Lumen stands on the work of people who made Neovim's plugin ecosystem what it is:

- [folke](https://github.com/folke) for [lazy.nvim](https://github.com/folke/lazy.nvim),
  [snacks.nvim](https://github.com/folke/snacks.nvim), [which-key](https://github.com/folke/which-key.nvim),
  [flash](https://github.com/folke/flash.nvim), [trouble](https://github.com/folke/trouble.nvim),
  [todo-comments](https://github.com/folke/todo-comments.nvim), [persistence](https://github.com/folke/persistence.nvim),
  [lazydev](https://github.com/folke/lazydev.nvim), [sidekick](https://github.com/folke/sidekick.nvim),
  [ts-comments](https://github.com/folke/ts-comments.nvim),
  and for [LazyVim](https://github.com/LazyVim/LazyVim), whose layout Lumen follows
- [mini.nvim](https://github.com/nvim-mini/mini.nvim) (icons, ai, surround, pairs, hipatterns)
- [blink.cmp](https://github.com/saghen/blink.cmp) and [friendly-snippets](https://github.com/rafamadriz/friendly-snippets)
- [grug-far.nvim](https://github.com/MagicDuck/grug-far.nvim)
- [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter) and its textobjects
- [conform.nvim](https://github.com/stevearc/conform.nvim) and [oil.nvim](https://github.com/stevearc/oil.nvim)
- [nvim-lint](https://github.com/mfussenegger/nvim-lint) and [nvim-dap](https://github.com/mfussenegger/nvim-dap)
- [mason.nvim](https://github.com/mason-org/mason.nvim), [mason-lspconfig](https://github.com/mason-org/mason-lspconfig.nvim)
  and [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig)
- [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim)
- [catppuccin](https://github.com/catppuccin/nvim)
- [neotest](https://github.com/nvim-neotest/neotest), [octo.nvim](https://github.com/pwntester/octo.nvim),
  [yazi.nvim](https://github.com/mikavilpas/yazi.nvim), [sqmeow.nvim](https://github.com/2giosangmitom/sqmeow.nvim),
  [org.nvim](https://github.com/xheisenbugx/org.nvim)
  and the other plugins the packs pull in
- and the [Neovim](https://github.com/neovim/neovim) team, for the built-ins Lumen is designed around

## License

[MIT](LICENSE)
