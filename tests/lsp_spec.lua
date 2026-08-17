local h = require("tests.helpers")
local rb = require("rootbridge")

test("models multiple attached LSP clients", function()
  local root = h.tempdir()
  local package = h.join(root, "app")
  local file = h.file(h.join(package, "src", "file.ts"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  local original = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    return {
      { id = 1, name = "typescript", root_dir = package, workspace_folders = nil },
      {
        id = 2,
        name = "eslint",
        config = { root_dir = root },
        workspace_folders = { { uri = vim.uri_from_fname(package), name = package } },
      },
    }
  end
  rb.invalidate(buffer)
  local context = rb.context(buffer)
  vim.lsp.get_clients = original
  h.eq(2, #context.roots.lsp)
  h.eq("typescript", context.roots.lsp[1].client_name)
  h.eq(package, context.roots.lsp[1].root)
  h.eq(root, context.roots.lsp[2].root)
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("allows LSP in project strategy", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "src", "file.ts"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  local original = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    return { { id = 3, name = "example", root_dir = root } }
  end
  rb.setup({ project = { strategy = { "lsp", "buffer", "cwd" } } })
  h.eq(root, rb.context(buffer).roots.project)
  rb.setup()
  vim.lsp.get_clients = original
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("refreshes context on LspAttach and LspDetach", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "file.lua"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  local original = vim.lsp.get_clients
  local clients = { { id = 8, name = "audit-lsp", root_dir = root } }
  vim.lsp.get_clients = function()
    return clients
  end

  rb.invalidate(buffer)
  h.eq(1, #rb.context(buffer).roots.lsp)
  vim.wait(20)

  local last_lsp_count
  local group = vim.api.nvim_create_augroup("RootBridgeTestLspLifecycle", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.bufnr == buffer then
        last_lsp_count = #event.data.roots.lsp
      end
    end,
  })

  clients = {}
  vim.api.nvim_exec_autocmds("LspDetach", { buffer = buffer, data = { client_id = 8 }, modeline = false })
  vim.wait(200, function()
    return last_lsp_count == 0
  end)
  h.eq(0, last_lsp_count)

  clients = { { id = 8, name = "audit-lsp", root_dir = root } }
  vim.api.nvim_exec_autocmds("LspAttach", { buffer = buffer, data = { client_id = 8 }, modeline = false })
  vim.wait(200, function()
    return last_lsp_count == 1
  end)
  h.eq(1, last_lsp_count)

  vim.api.nvim_del_augroup_by_id(group)
  vim.lsp.get_clients = original
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("contains failures while reading attached LSP clients", function()
  local root = h.tempdir()
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, h.file(h.join(root, "file.lua"), ""))
  local original = vim.lsp.get_clients
  vim.lsp.get_clients = function()
    error("simulated LSP failure")
  end
  rb.invalidate(buffer)
  local ok, context = pcall(rb.context, buffer)
  vim.lsp.get_clients = original
  h.truthy(ok)
  h.eq({}, context.roots.lsp)
  vim.api.nvim_buf_delete(buffer, { force = true })
end)
