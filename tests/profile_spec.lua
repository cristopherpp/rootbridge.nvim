local h = require("tests.helpers")
local rb = require("rootbridge")

test("profiles inert JavaScript metadata and reuses parsed manifests", function()
  local root = h.tempdir()
  local manifest = h.file(
    h.join(root, "package.json"),
    '{"name":"web","packageManager":"pnpm@10.0.0","scripts":{"build":"never execute me"}}'
  )
  local opts = { path = h.join(root, "src", "new.js") }
  local value = rb.profile(opts)
  h.eq("web", value.name)
  h.eq("javascript", value.ecosystem)
  h.eq("pnpm", value.package_manager)
  h.eq("never execute me", value.scripts.build)
  local original, calls = vim.json.decode, 0
  vim.json.decode = function(...)
    calls = calls + 1
    return original(...)
  end
  rb.profile(opts)
  vim.json.decode = original
  h.eq(0, calls)
  h.file(manifest, '{"name":"renamed-longer"}')
  h.eq("renamed-longer", rb.profile(opts).name)
  h.eq(nil, rb.profile(opts).package_manager)
  h.file(manifest, "{broken")
  h.eq(nil, rb.profile(opts).name)
  h.truthy(#rb.profile(opts).diagnostics > 0)
end)

test("profiles supported ecosystems conservatively", function()
  for _, case in ipairs({
    { "Cargo.toml", '[package] # comment\nname = "crate"', "rust", "crate", "cargo" },
    { "pyproject.toml", "[project]\nname = 'python-app'", "python", "python-app" },
    { "go.mod", "module example.test/api\ngo 1.23", "go", "example.test/api", "go" },
    { "composer.json", '{"name":"vendor/app"}', "php", "vendor/app", "composer" },
    { "build.gradle.kts", "", "java/kotlin", nil, "gradle" },
    { "CMakePresets.json", "{}", "c/c++" },
    { "mix.exs", "", "elixir", nil, "mix" },
  }) do
    local root = h.tempdir()
    h.file(h.join(root, case[1]), case[2])
    local profile = rb.profile({ path = h.join(root, "file.txt") })
    h.eq(case[3], profile.ecosystem)
    h.eq(case[4], profile.name)
    h.eq(case[5], profile.package_manager)
  end
end)

test("package manager inference respects ancestor lockfiles and conflicts", function()
  local root = h.tempdir()
  h.file(h.join(root, "package.json"), '{"workspaces":["apps/*"]}')
  h.file(h.join(root, "pnpm-lock.yaml"), "")
  local pkg = h.join(root, "apps", "web")
  h.file(h.join(pkg, "package.json"), "{}")
  local opts = { path = h.join(pkg, "index.js") }
  h.eq("pnpm", rb.profile(opts).package_manager)
  h.file(h.join(root, "yarn.lock"), "")
  h.eq(nil, rb.profile(opts).package_manager)
  h.truthy(#rb.profile(opts).diagnostics > 0)
end)

test("TOML metadata skips executable and multiline values and oversized files", function()
  local root = h.tempdir()
  local file =
    h.file(h.join(root, "Cargo.toml"), '[package]\ndescription = """\n[workspace]\nname = "fake"\n"""\nname = "real"')
  local value = require("rootbridge.metadata").toml(file)
  h.eq(nil, value.workspace)
  h.eq("real", value.package.name)
  local huge = h.raw_file(h.join(root, "huge.json"), string.rep("x", 1024 * 1024 + 1))
  local data, err = require("rootbridge.metadata").json(huge)
  h.eq(nil, data)
  h.truthy(err:match("size limit"))
end)

test("top-level TOML multiline strings cannot manufacture workspace sections", function()
  local root = h.tempdir()
  h.file(h.join(root, "Cargo.toml"), 'description = """\n[workspace]\n"""\n[package]\nname = "real"')
  h.eq(nil, rb.resolve(root).roots.workspace)
  h.eq("real", rb.profile({ path = root }).name)
end)
