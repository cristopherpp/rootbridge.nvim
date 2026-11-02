local h = require("tests.helpers")

test("installs commands and opens the native inspector", function()
  h.eq(2, vim.fn.exists(":RootBridge"))
  h.eq(2, vim.fn.exists(":RootBridgeRoot"))
  h.eq(2, vim.fn.exists(":RootBridgeInvalidate"))

  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  local source = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(source, h.file(h.join(root, "file.lua"), ""))
  vim.api.nvim_set_current_buf(source)
  vim.cmd("RootBridge")
  local inspector = vim.api.nvim_get_current_buf()
  h.eq("rootbridge", vim.bo[inspector].filetype)
  h.eq("RootBridge", vim.api.nvim_buf_get_lines(inspector, 0, 1, false)[1])
  vim.api.nvim_win_close(0, true)
  if vim.api.nvim_buf_is_valid(source) then
    vim.api.nvim_buf_delete(source, { force = true })
  end
end)

test("rejects unsupported RootBridgeRoot kinds cleanly", function()
  local ok, err = pcall(vim.cmd, "RootBridgeRoot lsp")
  h.eq(false, ok)
  h.truthy(tostring(err):match("expected project"))
end)

test("opens the inspector in a constrained UI", function()
  local original_columns, original_lines = vim.o.columns, vim.o.lines
  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  local source = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(source, h.file(h.join(root, "narrow.lua"), ""))
  vim.api.nvim_set_current_buf(source)

  vim.o.columns, vim.o.lines = 20, 8
  local ok, err = pcall(vim.cmd, "RootBridge")
  vim.o.columns, vim.o.lines = original_columns, original_lines
  if ok then
    vim.api.nvim_win_close(0, true)
  end
  if vim.api.nvim_buf_is_valid(source) then
    vim.api.nvim_buf_delete(source, { force = true })
  end
  h.truthy(ok, tostring(err))
end)

test("inspector explains profile, operation scopes and cache bounds", function()
  local root = h.tempdir()
  h.file(h.join(root, "package.json"), '{"name":"web"}')
  local lines = require("rootbridge.commands")._inspector_lines(require("rootbridge").resolve(root))
  local text = table.concat(lines, "\n")
  for _, expected in ipairs({ "ecosystem: javascript", "name: web", "Operation scopes", "policy:", "evictions" }) do
    h.truthy(text:find(expected, 1, true), expected)
  end
end)
