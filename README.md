# rootbridge.nvim

RootBridge is a lightweight project intelligence engine for Neovim. It answers “what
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

Open `:RootBridge` to inspect logical/real paths, roots, LSP clients, the lazy
profile, all operation scopes and their evidence/policies, resolver diagnostics,
and cache capacity/evictions. Close with `q` or Escape; normal scrolling works. `:RootBridgeRoot package` prints one root for scripts or manual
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

rb.scope("search", { path = "/code/app/src/main.ts" })
rb.explain_scope("test", { bufnr = 12 })
rb.profile([opts])
rb.workspace_info([opts])
rb.packages([opts])
rb.related([opts])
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

## Operation scopes

Policies are ordered lists of root kinds. The first available root wins:

```lua
require("rootbridge").setup({
  scopes = {
    search   = { "package", "workspace", "repository", "buffer" },
    test     = { "package", "workspace", "repository" },
    build    = { "package", "workspace", "repository" },
    git      = { "repository" },
    terminal = { "package", "workspace", "repository", "cwd" },
    -- Custom operation names are supported:
    format   = { "package", "buffer" },
  },
})

local rb = require("rootbridge")
local cwd = rb.scope("test")
local wide = rb.scope("search", { breadth = "workspace" })
local decision = rb.explain_scope("test", { path = "/code/app/src/main.ts" })
-- decision.root, kind, evidence, policy, effective_policy, attempts,
-- fallback_reason, path, bufnr
```

`scope()` returns a path or `nil`. A standalone file has no default test/build/git
scope; search uses its directory and terminal uses cwd. Unsaved/special buffers
have no filesystem roots, so only a policy containing `cwd` can succeed.
`breadth` requests **exactly** that kind: an unavailable workspace returns `nil`,
without silently narrowing the search. Explicit breadth overrides the operation
policy. All policies/breadths accept `package`, `workspace`, `repository`, `lsp`,
`buffer`, and `cwd`; policies must be nonempty. An override replaces the entire
list. Unknown operations, kinds, and malformed arguments raise descriptive errors.

All new APIs accept `{ path = ... }` or `{ bufnr = ... }`, mutually exclusively;
omitting both uses the current buffer. Path resolution never consults LSP clients.
An explicit `lsp` policy selects the nearest containing root/workspace folder,
with lexical tie-breaking; unrelated roots remain inspectable but cannot win.
`explain_scope()` includes every attempted kind, unavailable-root reasons, selected
evidence, and a fallback reason when earlier policy choices were unavailable.

## Lazy project profiles

```lua
local profile = require("rootbridge").profile()
-- {
--   root = "/repo/apps/web", name = "web", ecosystem = "javascript",
--   ecosystems = { "javascript" }, package_manager = "pnpm",
--   manifests = { "package.json" }, scripts = { build = "nuxt build" },
--   roots = { package = "/repo/apps/web", workspace = "/repo", ... },
--   evidence = { ... }, metadata = { ["package.json"] = { ... } },
--   diagnostics = { ... },
-- }
```

Profiles inspect the active package, or the workspace when there is no package.
Unknown fields are absent; no package/workspace yields an empty profile with the
context's roots. Multiple ecosystems are reported as `ecosystem = "mixed"`, with
an `ecosystems` list and no invented universal package manager. Names come from
manifest metadata, not directory-name guesses. Scripts are inert strings, never
executed. JSON/TOML metadata remains under its original manifest filename.

JavaScript package-manager evidence is an explicit `packageManager` field or a
lockfile in the package/enclosing workspace/repository. Conflicting lockfile
families leave the manager unknown. Cargo, Go, Composer, Mix, Maven and Gradle
manifests identify their own tool; Python managers require lockfile evidence.
Java/Kotlin, C/C++, Bazel and Elixir can have an ecosystem without a parsed name.

Reads are capped at 1 MiB; parsed metadata is cached by file size, mtime and ctime.
JSON objects are decoded with Neovim. The conservative TOML reader extracts simple
sections, quoted strings and arrays of strings, including multiline arrays and
comments. It does not implement full TOML validation, inheritance, dotted keys,
inline tables or computed values. Multiline string contents are skipped. JSONC,
XML, Gradle, Meson, Bazel and Elixir code are not evaluated or fully parsed;
unsupported identity fields remain unknown. Root discovery retains the existing
marker-based semantics for ecosystems without a full manifest parser.

## On-demand workspace intelligence

```lua
local rb = require("rootbridge")
local info = rb.workspace_info() -- root, ecosystem, manifest, packages,
                                -- supported, complete, truncated, diagnostics,
                                -- patterns, visited, cached
local members = rb.packages()    -- convenience list; use info for completeness
local links = rb.related()      -- dependencies, dependents, supported, complete
```

Members contain `root`, optional `name`, `ecosystem`, `manifest`, and membership
`evidence`. Discovery reads actual declarations:

| Workspace | Supported membership |
| --- | --- |
| npm/Yarn | `package.json` workspaces list or `workspaces.packages` |
| pnpm | YAML `packages:` block of scalar patterns, including `!` exclusions, plus the root package |
| Cargo | `[workspace].members`, `.exclude`, and the root package if present |
| Go | `go.work` literal `use` directives and blocks |

Literal relative paths and `*`, `?`, `**` patterns are supported for npm/pnpm/Cargo;
Go `use` paths are literal. The pnpm root package is always included, matching
[pnpm workspace semantics](https://github.com/pnpm/pnpm/blob/main/pnpm/docs/settings.md). Discovery skips
symlinks and `.git`, `node_modules`, `target`, `vendor`, `.venv`; it stays inside
the workspace. External members, YAML flow/anchor syntax, brace/character-class
globs, implicit Cargo path-dependency membership, and executable Gradle/Nx/Bazel
workspace definitions are outside this implementation. Unsupported declarations
are reported as incomplete; an unsupported workspace or absent workspace returns
an empty list and diagnostics. `complete` describes the supported declared-member
discovery, not [Cargo's implicit path-dependency membership](https://doc.rust-lang.org/cargo/reference/workspaces.html).

Default budgets are 256 packages, 4096 traversal entries/steps, and depth 12.
Hitting a budget yields `truncated = true` and `complete = false`. Results are
sorted by path; if traversal is truncated, the partial subset can depend on
filesystem entry order. Budgets are configurable; enumeration is synchronous,
on demand, and bounded. Use `invalidate(workspace_path)` to rediscover members
created externally.

Relationships currently cover only explicit JavaScript `workspace:*`,
`workspace:^`, `workspace:~`, relative `workspace:`, `file:` and `link:` dependencies between discovered members. Edges include source/target
roots, dependency field, name and manifest evidence. Ambiguous names and ordinary
registry version ranges do not create inferred local edges. Other ecosystems
return `supported = false`; an empty edge list is not a complete dependency graph.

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
  cache = { enabled = true, max_entries = 4096 },
  workspace = { max_packages = 256, max_entries = 4096, max_depth = 12 },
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
| C/C++ | — | valid `CMakePresets.json`, `meson.build` starting with `project()` |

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

Intent-based picker recipes keep existing adapters compatible:

```lua
local rb = require("rootbridge")
local cwd = rb.scope("search", { breadth = "workspace" })
if cwd then
  require("telescope.builtin").find_files({ cwd = cwd })
  require("fzf-lua").files({ cwd = cwd })
  Snacks.picker.files({ cwd = cwd })
end
-- Pass rb.scope("test"), rb.scope("build"), rb.scope("terminal"), or
-- rb.scope("git") to the corresponding consumer, handling nil explicitly.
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
`resolve` must be a function. Candidates must normalize to existing ancestor
directories. A resolver can explicitly set `allow_external = true` in its
registration to return an existing directory outside the source ancestry (for
example, a separately mounted tool workspace). Invalid candidates are rejected
with diagnostics; registration order breaks equal-distance ties. Resolver failures are contained and appear in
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
The shared LRU cache is bounded by `cache.max_entries` (default 4096), across
contexts, ancestor results, parsed manifests and workspace enumerations. Public
results are copies. Inspect `require("rootbridge.cache").stats()` for namespace
counts, hits, misses, capacity and evictions.

Buffer rename/deletion and LSP attach/detach refresh or remove buffer entries.
Writes to supported manifests, lockfiles and configured markers invalidate
contexts below that directory and any enclosing workspace enumeration, preserving
unrelated package contexts. Manifest renames invalidate old and new locations.
Entering an already observed buffer checks its current cwd/LSP context; entering
an unobserved buffer alone does not emit an event. LSP roots come only from
attached clients; RootBridge never starts or configures servers.

Use `rb.invalidate(path)` after external filesystem changes (including newly
created/deleted manifests or workspace members). Pass the manifest path or the
affected directory. `invalidate(bufnr)` refreshes that buffer's discovery;
`invalidate()` clears everything. External custom resolver dependencies require
explicit invalidation. Metadata reads check file size and timestamps on subsequent
profile calls; cached root contexts and workspace enumerations rely on lifecycle
events or explicit invalidation. No watcher or external process runs.

Resolution depends on ancestor depth and configured resolvers, not repository
file count. Profiling inspects a fixed list of manifests and lockfiles only when
requested. Workspace traversal only occurs through `workspace_info()`, `packages()`
or `related()`. See [measured benchmarks](BENCHMARKS.md) for environment, baseline
comparison, synthetic fixtures, and timing variability.

Run the fixture suite and repeatable cache benchmark with:

```sh
nvim --clean --headless -u tests/minimal_init.lua -l tests/run.lua
nvim --clean --headless -u tests/minimal_init.lua -l tests/benchmark.lua
```

When a root looks wrong, inspect `:RootBridge`, call `rb.explain()`, then use
`:checkhealth rootbridge`. Malformed manifests are skipped safely. Unsaved
buffers fall back to `cwd`; files without markers fall back to their directory.

## Contributing

Run the fixture suite and StyLua checks before proposing changes. RootBridge deliberately excludes
sessions, task execution, automatic `cd`, terminal/test/debugger management, LSP
configuration, dependency installation, and project-local executable config.

## License

Apache-2.0. See [LICENSE](LICENSE). The previous README and package metadata
incorrectly said MIT; the repository license file remains unchanged.
