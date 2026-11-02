local h = require("tests.helpers")
local rb = require("rootbridge")

test("bounds caches with LRU eviction and isolates returned values", function()
  rb.setup({ cache = { max_entries = 3 } })
  local cache = require("rootbridge.cache")
  cache.set("a", { 1 })
  cache.set("b", { 2 })
  cache.set("c", { 3 })
  local value = cache.get("a")
  value[1] = 9
  cache.set("d", { 4 })
  h.eq(false, select(2, cache.get("b")))
  h.eq({ 1 }, cache.get("a"))
  h.eq(3, cache.stats().entries)
  h.truthy(cache.stats().evictions > 0)
  rb.setup()
end)

test("invalidates manifest descendants without evicting sibling packages", function()
  local root = h.tempdir()
  local a = h.file(h.join(root, "a", "src", "a.js"), "")
  local b = h.file(h.join(root, "b", "b.js"), "")
  rb.resolve(a)
  rb.resolve(b)
  local manifest = h.file(h.join(root, "a", "package.json"), '{"name":"a"}')
  rb.invalidate(manifest)
  h.eq(h.join(root, "a"), rb.resolve(a).roots.package)
  h.eq(true, rb.resolve(b).metadata.cached)
  vim.fn.delete(manifest)
  rb.invalidate(manifest)
  h.eq(nil, rb.resolve(a).roots.package)
end)

test("manifest writes refresh affected observed buffers", function()
  local root = h.tempdir()
  local source = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(source, h.file(h.join(root, "src", "a.py"), ""))
  rb.context(source)
  local manifest = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(manifest, h.file(h.join(root, "pyproject.toml"), "[project]"))
  vim.api.nvim_exec_autocmds("BufWritePost", { buffer = manifest })
  vim.wait(30)
  h.eq(root, rb.context(source).roots.package)
  vim.api.nvim_buf_delete(source, { force = true })
  vim.api.nvim_buf_delete(manifest, { force = true })
end)

test("keeps logical symlink paths and records real paths", function()
  if vim.fn.has("win32") == 1 then
    return
  end
  local root = h.tempdir()
  local real = h.directory(h.join(root, "real"))
  h.file(h.join(real, "package.json"), "{}")
  h.file(h.join(real, "index.js"), "")
  local link = h.join(root, "link")
  assert(vim.uv.fs_symlink(real, link, { dir = true }))
  local context = rb.resolve(h.join(link, "index.js"))
  h.eq(link, context.roots.package)
  h.eq(h.join(real, "index.js"), context.metadata.real_path)
end)

test("rejects unrelated LSP roots and selects nearest workspace folder deterministically", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "app", "a.js"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  local original = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    return {
      { id = 2, root_dir = h.join(root, "other"), workspace_folders = { { uri = "https://example.test" } } },
      { id = 1, root_dir = root, workspace_folders = { { uri = vim.uri_from_fname(h.join(root, "app")) } } },
    }
  end
  rb.setup({ project = { strategy = { "lsp", "buffer" } } })
  h.eq(h.join(root, "app"), rb.context(buffer).roots.project)
  vim.lsp.get_clients = function()
    return { { id = 2, root_dir = h.join(root, "other") } }
  end
  h.eq(h.join(root, "app"), rb.context(buffer).roots.project)
  vim.lsp.get_clients = original
  rb.setup()
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("validates custom roots and requires explicit external-root opt-in", function()
  local root, external = h.tempdir(), h.tempdir()
  local file = h.file(h.join(root, "a.txt"), "")
  for i, value in ipairs({
    42,
    { bad = true },
    { kind = "package", root = external },
    { kind = "package", root = file },
    { kind = "package", root = "bad\0path" },
  }) do
    assert(rb.register_resolver({
      name = "invalid-regression-" .. i,
      kinds = { "package" },
      resolve = function(source)
        if source.path == file then
          return value
        end
      end,
    }))
  end
  local context = rb.resolve(file)
  h.eq(nil, context.roots.package)
  h.eq(5, #context.metadata.diagnostics)
  assert(rb.register_resolver({
    name = "external-regression",
    kinds = { "workspace" },
    allow_external = true,
    resolve = function(source)
      if source.path == file then
        return { kind = "workspace", root = external }
      end
    end,
  }))
  h.eq(external, rb.resolve(file).roots.workspace)
end)

test("buffer renames replace cached roots and deleted buffers release entries", function()
  local root = h.tempdir()
  local a, b = h.join(root, "a"), h.join(root, "b")
  h.file(h.join(a, "package.json"), "{}")
  h.file(h.join(b, "go.mod"), "module b")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, h.join(a, "new.js"))
  h.eq(a, rb.context(buffer).roots.package)
  vim.api.nvim_buf_set_name(buffer, h.join(b, "new.go"))
  h.eq(b, rb.context(buffer).roots.package)
  local key = rb.context(buffer).metadata.cache_key
  vim.api.nvim_buf_delete(buffer, { force = true })
  h.eq(false, select(2, require("rootbridge.cache").get(key)))
end)

test("nested Meson and CMake fragments do not become package boundaries", function()
  local root = h.tempdir()
  h.file(h.join(root, "meson.build"), "# project definition\nproject('root', 'c')")
  h.file(h.join(root, "src", "meson.build"), "executable('app', 'main.c')")
  h.file(h.join(root, "src", "CMakeLists.txt"), "add_library(example main.c)")
  h.file(h.join(root, "src", "CMakePresets.json"), "not json")
  h.eq(root, rb.resolve(h.join(root, "src", "main.c")).roots.package)
end)

test("long sessions stay within configured cache capacity", function()
  local root = h.tempdir()
  h.file(h.join(root, "package.json"), "{}")
  rb.setup({ cache = { max_entries = 128 } })
  for i = 1, 180 do
    rb.resolve(h.join(root, "file" .. i .. ".js"))
  end
  h.truthy(require("rootbridge.cache").stats().entries <= 128)
  rb.setup()
end)

test("resolver isolation does not multiply manifest diagnostics", function()
  local root = h.tempdir()
  h.file(h.join(root, "package.json"), "invalid")
  local context = rb.resolve(h.join(root, "index.js"))
  h.eq(1, #context.metadata.diagnostics)
  h.eq("javascript", context.metadata.diagnostics[1].resolver)
end)
