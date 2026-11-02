local h = require("tests.helpers")
local rb = require("rootbridge")
local function measure(callback, count)
  collectgarbage("collect")
  local started = vim.uv.hrtime()
  for _ = 1, count or 1 do
    callback()
  end
  return (vim.uv.hrtime() - started) / 1000000
end

rb.setup()
local root = h.tempdir()
h.directory(h.join(root, ".git"))
local file = h.file(h.join(root, "a", "b", "c", "d", "file.lua"), "")
rb.resolve(file)
print(("10000 cached resolutions: %.2fms"):format(measure(function()
  rb.resolve(file)
end, 10000)))
h.cleanup()

print(("Environment: Neovim %s; %s; %s"):format(tostring(vim.version()), jit.version, vim.uv.os_uname().sysname))
for _, size in ipairs({ 10, 100, 1000 }) do
  root = h.tempdir()
  h.directory(h.join(root, ".git"))
  h.file(h.join(root, "package.json"), '{"workspaces":["packages/*"]}')
  for i = 1, size do
    local directory = h.join(root, "packages", ("p%04d"):format(i))
    h.file(h.join(directory, "package.json"), vim.json.encode({ name = "p" .. i, scripts = { test = "example" } }))
    for j = 1, 4 do
      h.file(h.join(directory, "src", "file" .. j .. ".js"), "")
    end
  end
  file = h.join(root, "packages", "p0001", "src", "file1.js")
  rb.setup({ workspace = { max_packages = 1200, max_entries = 10000 } })
  local cold = measure(function()
    rb.invalidate()
    rb.resolve(file)
  end, 10) / 10
  local warm = measure(function()
    rb.resolve(file)
  end, 1000)
  local scope = measure(function()
    rb.scope("test", { path = file })
  end, 1000)
  local profile = measure(function()
    rb.profile({ path = file })
  end, 100)
  local info
  local enumeration = measure(function()
    info = rb.workspace_info({ path = file })
  end)
  print(
    ("%4d packages / %4d source files: cold %.3fms; cached x1000 %.2fms; scope x1000 %.2fms; profile x100 %.2fms; enumerate %.2fms (%d members, %d visits, complete=%s)"):format(
      size,
      size * 4,
      cold,
      warm,
      scope,
      profile,
      enumeration,
      #info.packages,
      info.visited,
      tostring(info.complete)
    )
  )
  h.cleanup()
end
rb.setup()
vim.cmd("quit")
