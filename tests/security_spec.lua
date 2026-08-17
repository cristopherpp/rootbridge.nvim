local h = require("tests.helpers")
local rb = require("rootbridge")

test("does not mutate cwd while resolving context", function()
  local cwd = vim.fn.getcwd()
  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  rb.resolve(h.file(h.join(root, "file.lua"), ""))
  h.eq(cwd, vim.fn.getcwd())
end)

test("does not execute project-local RootBridge files", function()
  local root = h.tempdir()
  local sentinel = "rootbridge_audit_project_code_executed"
  vim.g[sentinel] = nil
  h.file(h.join(root, ".rootbridge.lua"), ("vim.g.%s = true"):format(sentinel))
  rb.resolve(h.file(h.join(root, "file.lua"), ""))
  h.eq(nil, vim.g[sentinel])
end)
