local h = require("tests.helpers")
local rb = require("rootbridge")

test("scope defaults choose package, workspace, repository and explicit breadth", function()
  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  h.file(h.join(root, "pnpm-workspace.yaml"), "packages:\n  - apps/*")
  local pkg = h.join(root, "apps", "web")
  h.file(h.join(pkg, "package.json"), '{"name":"web"}')
  local file = h.file(h.join(pkg, "src", "index.js"), "")
  for _, operation in ipairs({ "search", "test", "build", "terminal" }) do
    h.eq(pkg, rb.scope(operation, { path = file }))
  end
  h.eq(root, rb.scope("git", { path = file }))
  h.eq(root, rb.scope("search", { path = file, breadth = "workspace" }))
  local explanation = rb.explain_scope("test", { path = file })
  h.eq("package", explanation.kind)
  h.eq("package.json", explanation.evidence[1].marker)
  h.eq(nil, explanation.fallback_reason)
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  h.eq(pkg, rb.scope("test", { bufnr = buffer }))
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("scope policies fall back at every position without inventing test roots", function()
  local root = h.tempdir()
  local volume
  for ancestor in require("rootbridge.path").ancestors(root) do
    volume = ancestor
  end
  local standalone = h.join(volume, "rootbridge-no-project-fixture", "src")
  local file = h.join(standalone, "plain.lua")
  for _, operation in ipairs({ "test", "build", "git" }) do
    h.eq(nil, rb.scope(operation, { path = file }))
  end
  h.eq(standalone, rb.scope("search", { path = file }))
  h.eq(nil, rb.scope("search", { path = file, breadth = "workspace" }))
  h.eq(vim.fs.normalize(vim.fn.getcwd()), rb.scope("terminal", { path = file }))
  file = h.file(h.join(root, "src", "plain.lua"), "")
  h.directory(h.join(root, ".git"))
  rb.invalidate(root)
  h.eq("repository", rb.explain_scope("test", { path = file }).kind)
  h.file(h.join(root, "go.work"), "go 1.23")
  rb.invalidate(root)
  local value = rb.explain_scope("build", { path = file })
  h.eq("workspace", value.kind)
  h.truthy(value.fallback_reason)
  h.eq(2, #value.attempts)
  local scratch = vim.api.nvim_create_buf(false, true)
  h.eq(nil, rb.scope("search", { bufnr = scratch }))
  h.eq(nil, rb.scope("test", { bufnr = scratch }))
  h.truthy(rb.scope("terminal", { bufnr = scratch }))
  vim.api.nvim_buf_delete(scratch, { force = true })
end)

test("scope overrides replace policies and support named consumer operations", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "a.py"), "")
  h.file(h.join(root, "pyproject.toml"), "[project]")
  rb.setup({ scopes = { search = { "cwd" }, format = { "package" } } })
  h.eq(root, rb.scope("format", { path = file }))
  h.eq({ "cwd" }, rb.explain_scope("search", { path = file }).policy)
  rb.setup()
end)

test("scope argument and policy validation is consistent", function()
  for _, args in ipairs({
    { "unknown" },
    { "test", 2 },
    { "test", { breadth = "bad" } },
    { "test", { bufnr = 0, path = "x" } },
    { "test", { bufnr = 1.5 } },
    { "test", { path = false } },
  }) do
    h.eq(false, pcall(rb.scope, unpack(args)))
  end
  for _, scopes in ipairs({ { test = {} }, { test = { "bad" } }, { test = { only = "package" } } }) do
    h.eq(false, pcall(rb.setup, { scopes = scopes }))
  end
  rb.setup()
end)
