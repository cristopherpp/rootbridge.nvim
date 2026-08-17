local h = require("tests.helpers")
local rb = require("rootbridge")

test("emits RootBridgeChanged only for semantic changes", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "src", "file.lua"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  local count = 0
  local group = vim.api.nvim_create_augroup("RootBridgeTestEvent", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.bufnr == buffer then
        count = count + 1
      end
    end,
  })

  rb.context(buffer)
  rb.context(buffer)
  vim.wait(100, function()
    return count == 1
  end)
  h.eq(1, count)

  h.file(h.join(root, "pyproject.toml"), "[project]\nname = 'example'")
  rb.invalidate(buffer)
  rb.context(buffer)
  vim.wait(100, function()
    return count == 2
  end)
  h.eq(2, count)

  vim.api.nvim_del_augroup_by_id(group)
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("snapshots RootBridgeChanged payloads before scheduling", function()
  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  local file = h.file(h.join(root, "file.lua"), "")
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, file)
  vim.wait(20)
  require("rootbridge.events").forget(buffer)
  rb.invalidate(buffer)

  local emitted_project
  local group = vim.api.nvim_create_augroup("RootBridgeTestSnapshot", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.bufnr == buffer then
        emitted_project = event.data.roots.project
      end
    end,
  })

  local context = rb.context(buffer)
  context.roots.project = "tampered-after-resolution"
  vim.wait(100, function()
    return emitted_project ~= nil
  end)
  h.eq(root, emitted_project)

  vim.api.nvim_del_augroup_by_id(group)
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("does not resolve or emit merely because a buffer is entered", function()
  local root = h.tempdir()
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, h.file(h.join(root, "file.lua"), ""))
  vim.wait(20)
  require("rootbridge.events").forget(buffer)

  local count = 0
  local group = vim.api.nvim_create_augroup("RootBridgeTestBufEnter", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.bufnr == buffer then
        count = count + 1
      end
    end,
  })
  vim.api.nvim_exec_autocmds("BufEnter", { buffer = buffer, modeline = false })
  vim.wait(30)
  h.eq(0, count)

  vim.api.nvim_del_augroup_by_id(group)
  vim.api.nvim_buf_delete(buffer, { force = true })
end)

test("observes context when a file is read", function()
  local root = h.tempdir()
  h.directory(h.join(root, ".git"))
  local file = h.file(h.join(root, "opened.lua"), "")
  local emitted
  local group = vim.api.nvim_create_augroup("RootBridgeTestBufRead", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.roots.repository == root then
        emitted = event.data
      end
    end,
  })

  vim.cmd("edit " .. vim.fn.fnameescape(file))
  vim.wait(200, function()
    return emitted ~= nil
  end)
  h.truthy(emitted)
  h.eq(root, emitted.roots.repository)

  vim.api.nvim_del_augroup_by_id(group)
  vim.cmd("bdelete!")
end)

test("observes cwd-backed context changes", function()
  local original_cwd = vim.fn.getcwd()
  local target = h.tempdir()
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_set_current_buf(buffer)
  rb.invalidate(buffer)
  rb.context(buffer)
  vim.wait(20)

  local emitted_project
  local group = vim.api.nvim_create_augroup("RootBridgeTestDirChanged", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "RootBridgeChanged",
    callback = function(event)
      if event.data and event.data.bufnr == buffer then
        emitted_project = event.data.roots.project
      end
    end,
  })

  vim.cmd("cd " .. vim.fn.fnameescape(target))
  vim.wait(200, function()
    return emitted_project == target
  end)
  local observed = emitted_project
  vim.api.nvim_del_augroup_by_id(group)
  vim.cmd("cd " .. vim.fn.fnameescape(original_cwd))
  h.eq(target, observed)
  if vim.api.nvim_buf_is_valid(buffer) then
    vim.api.nvim_buf_delete(buffer, { force = true })
  end
end)
