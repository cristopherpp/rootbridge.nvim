# rootbridge.nvim

RootBridge is a semantic project-context engine for Neovim. It answers “what
project context does this buffer belong to?” without pretending every tool
needs the same working directory.

A file in a monorepo can simultaneously belong to a Git repository, a
workspace, a package, an ergonomic local project, and one or more LSP roots:

```text
buffer ──┬─ repository  /code/product
         ├─ workspace   /code/product
         ├─ package     /code/product/apps/web
         ├─ project     /code/product/apps/web
         └─ LSP         /code/product/apps/web (vue_ls, eslint)
```

RootBridge discovers and explains those contexts. It never changes `cwd`
automatically, executes project files, or manages the tools consuming roots.
The runtime has no dependencies beyond Neovim 0.11+.

## Installation

With native `vim.pack` (Neovim 0.12 and versions providing it):

```lua
vim.pack.add({ "https://github.com/cristopherpp/rootbridge.nvim" })
```

With lazy.nvim:

```lua
{ "cristopherpp/rootbridge.nvim", opts = {} }
```

With another manager, install the Git repository on `runtimepath`. `setup()` is
optional; defaults work as soon as the plugin is loaded. Neovim 0.11 users can
use lazy.nvim or another existing package/plugin manager.

## Quick start

```lua
local rb = require("rootbridge")

local context = rb.context()       -- current buffer
local project = rb.project()
local package = rb.get("package")
local workspace = rb.workspace()
local repository = rb.repository()
```

Open `:RootBridge` to inspect roots, LSP clients, evidence, resolver names, and
cache status. `:RootBridgeRoot package` prints one root for scripts or manual
use.

## Root types

- `repository`: nearest Git boundary, including `.git` directories and gitfiles.
- `workspace`: a multi-package boundary such as pnpm, Cargo, Go, Gradle, or Bazel.
- `package`: nearest independently meaningful language package.
- `project`: the first available root in a configurable precedence list.
- `lsp`: all roots and workspace folders observed from attached LSP clients.

The default project precedence is `package`, `workspace`, `repository`, buffer
directory, then Neovim's current working directory. Put `lsp` anywhere in that
list when an LSP-defined root should participate.

## API

```lua
rb.context([bufnr])
rb.resolve(path)
rb.get(kind, { bufnr = 12 })
rb.get(kind, { path = "/code/project/file.lua" })

rb.project([opts])
rb.package([opts])
rb.workspace([opts])
rb.repository([opts])
rb.lsp([opts])

rb.explain([bufnr]) -- complete context, evidence, diagnostics, cache metadata
rb.invalidate([bufnr_or_path])
rb.register_resolver(spec)
```

`get()` accepts either `path` or `bufnr`, not both, and reports invalid public
arguments without passing low-level API errors through to callers.

`context()` returns:

```lua
{
  bufnr = 4,
  path = "/code/product/apps/web/pages/index.vue",
  directory = "/code/product/apps/web/pages",
  roots = {
    repository = "/code/product",
    workspace = "/code/product",
    package = "/code/product/apps/web",
    project = "/code/product/apps/web",
    lsp = {
      {
        client_id = 2,
        client_name = "vue_ls",
        root = "/code/product/apps/web",
        workspace_folders = nil,
      },
    },
  },
  evidence = {},
  metadata = { cached = false, diagnostics = {} },
}
```

Path resolution preserves a normalized logical path and records `real_path`
separately when available; it does not force symlink resolution. Existing
directories are recognized directly. A nonexistent path is conservatively
interpreted as a file path, so its parent becomes the buffer-directory fallback.
Special buffers and URI-style names are treated like unsaved buffers.

## Commands

- `:RootBridge` opens the native inspector.
- `:RootBridgeRoot [project|package|workspace|repository]` prints a root.
- `:RootBridgeInvalidate` invalidates and recomputes the current buffer.
- `:checkhealth rootbridge` checks compatibility, configuration, resolvers,
  integrations, diagnostics, and cache state.

No global keymaps are installed.

## Configuration

```lua
require("rootbridge").setup({
  project = {
    strategy = {
      "package",
      "lsp",
      "workspace",
      "repository",
      "buffer",
      "cwd",
    },
  },
  markers = {
    workspace = { ".company-workspace" },
    package = { ".company-package" },
  },
  cache = { enabled = true },
  integrations = {
    telescope = true,
    ["fzf-lua"] = true,
    snacks = true,
  },
})
```

Configured markers are inert filenames, never Lua files that RootBridge sources.
Invalid strategies and marker definitions fail early with a useful error.

## Supported ecosystems

| Ecosystem | Workspace evidence | Package evidence |
| --- | --- | --- |
| Git | — | `.git` repository boundary |
| JavaScript | pnpm, Nx, Lerna, Turbo, `package.json#workspaces` | valid `package.json`, Deno manifests |
| Rust | `Cargo.toml` with `[workspace]` | `Cargo.toml` with `[package]` |
| Go | `go.work` | `go.mod` |
| Python | — | `pyproject.toml` |
| PHP | — | valid `composer.json` |
| Elixir | — | `mix.exs` |
| Java/Kotlin | Gradle settings | Maven POM and Gradle build files |
| Bazel | `MODULE.bazel`, `WORKSPACE`, `WORKSPACE.bazel` | — |
| C/C++ | — | `CMakePresets.json`, `meson.build` |

The choices are conservative. In particular, nested `CMakeLists.txt` files are
not assumed to be packages, and Python has no invented universal workspace
semantic.

## Monorepo example

Given a pnpm repository containing `apps/web/package.json`, a buffer under
`apps/web/src` resolves repository/workspace to the repository and package/project
to `apps/web`. Consumers can then deliberately choose:

```lua
local rb = require("rootbridge")
local search_cwd = rb.workspace()
local test_cwd = rb.package()
local git_cwd = rb.repository()
```

## Optional picker adapters

Adapters are lazy and return `false, error` when their plugin is unavailable.

```lua
require("rootbridge.integrations.telescope").files("workspace")
require("rootbridge.integrations.telescope").grep("package")

require("rootbridge.integrations.fzf_lua").files("project")
require("rootbridge.integrations.fzf_lua").grep("workspace")

require("rootbridge.integrations.snacks").files("package")
require("rootbridge.integrations.snacks").grep("project")
```

Telescope also exposes `project_files`, `package_files`, `workspace_files`,
`repository_files` and corresponding `_grep` functions after:

```lua
require("telescope").load_extension("rootbridge")
```

## Integration recipes

Most plugins need no adapter—pass the stable API where they accept `cwd`:

```lua
local function package_root()
  return require("rootbridge").package()
end

-- Telescope / fzf-lua / Snacks
require("telescope.builtin").find_files({ cwd = package_root() })
require("fzf-lua").files({ cwd = package_root() })
Snacks.picker.files({ cwd = package_root() })

-- nvim-tree / neo-tree (explicit user actions)
require("nvim-tree.api").tree.open({ path = require("rootbridge").workspace() })
vim.cmd("Neotree dir=" .. vim.fn.fnameescape(require("rootbridge").workspace()))

-- Built-in terminal / toggleterm
vim.cmd("belowright new | lcd " .. vim.fn.fnameescape(package_root()) .. " | terminal")
require("toggleterm.terminal").Terminal:new({ dir = package_root() }):toggle()

-- conform.nvim formatter definition
require("conform").setup({
  formatters = { prettier = { cwd = package_root } },
})

-- nvim-lint linter definition
require("lint").linters.eslint.cwd = package_root

-- neotest adapters commonly accept cwd/root callbacks
local test_root = package_root()

-- nvim-dap
require("dap").configurations.lua = { { cwd = package_root } }

-- overseer.nvim task options
require("overseer").new_task({ cwd = package_root() })

-- gitsigns.nvim custom actions can use the repository root
local git_root = require("rootbridge").repository()
```

Exact third-party option names can change; consult each plugin's documentation.
RootBridge intentionally does not synchronize explorers or mutate directories.

## Custom resolvers

```lua
local ok, err = require("rootbridge").register_resolver({
  name = "acme",
  kinds = { "workspace" },
  resolve = function(source)
    local marker = vim.fs.find("acme.workspace", {
      path = source.directory,
      upward = true,
    })[1]
    if marker then
      return {
        kind = "workspace",
        root = vim.fs.dirname(marker),
        marker = "acme.workspace",
        reason = "found an Acme workspace manifest",
      }
    end
  end,
})
```

Names must be unique, kinds must be `repository`, `workspace`, or `package`, and
`resolve` must be a function. Resolver failures are contained and appear in
context diagnostics and health output instead of interrupting editing.

## Events

RootBridge emits `User RootBridgeChanged` when a buffer's semantic path or roots
change, including relevant file, LSP, and current-directory lifecycle events.
Identical contexts do not produce repeated events.

```lua
vim.api.nvim_create_autocmd("User", {
  pattern = "RootBridgeChanged",
  callback = function(event)
    local bufnr = event.data and event.data.bufnr or event.buf
    -- Reconfigure a consumer for bufnr here.
  end,
})
```

On Neovim 0.11+, `event.data` contains `bufnr` and an immutable-at-emission
snapshot of `roots`.

## Performance and troubleshooting

Complete contexts are cached by normalized path/buffer, current directory, and
attached-LSP signature. Ancestor marker checks are reused across sibling files.
Buffer rename and LSP attach/detach events invalidate buffer entries; filesystem
changes use explicit `invalidate()`. No filesystem watcher or external process
runs during resolution.

Run the fixture suite and repeatable cache benchmark with:

```sh
nvim --clean --headless -u tests/minimal_init.lua -l tests/run.lua
nvim --clean --headless -u tests/minimal_init.lua -l tests/benchmark.lua
```

When a root looks wrong, inspect `:RootBridge`, call `rb.explain()`, then use
`:checkhealth rootbridge`. Malformed manifests are skipped safely. Unsaved
buffers fall back to `cwd`; files without markers fall back to their directory.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). RootBridge v1 deliberately excludes
sessions, task execution, automatic `cd`, terminal/test/debugger management, LSP
configuration, dependency installation, and project-local executable config.

## License

MIT. See [LICENSE](LICENSE).
