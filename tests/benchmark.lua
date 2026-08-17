local helper = require("tests.helpers")
local rb = require("rootbridge")

rb.setup()
local root = helper.tempdir()
helper.directory(helper.join(root, ".git"))
local file = helper.file(helper.join(root, "a", "b", "c", "d", "file.lua"), "")

rb.resolve(file)
local started = vim.uv.hrtime()
for _ = 1, 10000 do
  rb.resolve(file)
end
local elapsed_ms = (vim.uv.hrtime() - started) / 1000000
local stats = require("rootbridge.cache").stats()
print(("10000 cached resolutions: %.2fms (%d cache hits)"):format(elapsed_ms, stats.hits))

helper.cleanup()
vim.cmd("quit")
