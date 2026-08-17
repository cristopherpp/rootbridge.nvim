local h = require("tests.helpers")
local rb = require("rootbridge")

test("covers Go workspace and package semantics", function()
  local root = h.tempdir()
  h.file(h.join(root, "go.work"), "go 1.23\nuse ./services/api")
  local package = h.join(root, "services", "api")
  h.file(h.join(package, "go.mod"), "module example.test/api")
  local context = rb.resolve(h.file(h.join(package, "main.go"), "package main"))
  h.eq(root, context.roots.workspace)
  h.eq(package, context.roots.package)
end)

test("resolves conservative package markers across ecosystems", function()
  local cases = {
    { marker = "pyproject.toml", contents = "[project]\nname = 'example'" },
    { marker = "composer.json", contents = '{"name":"example/app"}' },
    { marker = "mix.exs", contents = "defmodule Example.MixProject do\nend" },
    { marker = "pom.xml", contents = "<project></project>" },
    { marker = "deno.json", contents = "{}" },
    { marker = "CMakePresets.json", contents = "{}" },
    { marker = "meson.build", contents = "project('example')" },
  }
  for _, case in ipairs(cases) do
    local root = h.tempdir()
    h.file(h.join(root, case.marker), case.contents)
    local file = h.file(h.join(root, "src", "file.txt"), "")
    h.eq(root, rb.resolve(file).roots.package, "failed marker " .. case.marker)
  end
end)

test("resolves Gradle and Bazel workspace markers", function()
  for _, marker in ipairs({ "settings.gradle.kts", "MODULE.bazel" }) do
    local root = h.tempdir()
    h.file(h.join(root, marker), "")
    local file = h.file(h.join(root, "module", "file.txt"), "")
    h.eq(root, rb.resolve(file).roots.workspace, "failed marker " .. marker)
  end
end)

test("recognizes Cargo section headers at end of file", function()
  local root = h.tempdir()
  h.raw_file(h.join(root, "Cargo.toml"), 'resolver = "2"\n[workspace]')
  local context = rb.resolve(h.file(h.join(root, "src", "lib.rs"), ""))
  h.eq(root, context.roots.workspace)
end)

test("does not treat directories named like manifests as packages", function()
  local root = h.tempdir()
  h.directory(h.join(root, "pyproject.toml"))
  local context = rb.resolve(h.file(h.join(root, "main.py"), ""))
  h.eq(nil, context.roots.package)
end)

test("records selected evidence and project strategy", function()
  local root = h.tempdir()
  h.file(h.join(root, "pyproject.toml"), "[project]\nname = 'example'")
  local context = rb.resolve(h.file(h.join(root, "main.py"), ""))
  h.eq("package", context.metadata.project_strategy)
  local found = false
  for _, evidence in ipairs(context.evidence) do
    if evidence.kind == "package" and evidence.selected and evidence.marker == "pyproject.toml" then
      found = true
    end
  end
  h.truthy(found, "expected selected package evidence")
end)

test("validates configuration", function()
  local ok, err = pcall(rb.setup, { project = { strategy = { "mystery" } } })
  h.eq(false, ok)
  h.truthy(tostring(err):match("unknown project strategy"))
  local map_ok = pcall(rb.setup, { markers = { package = { custom = ".marker" } } })
  h.eq(false, map_ok)
  local integration_ok = pcall(rb.setup, { integrations = false })
  h.eq(false, integration_ok)
  rb.setup()
end)
