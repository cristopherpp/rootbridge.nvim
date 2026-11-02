local h = require("tests.helpers")
local rb = require("rootbridge")

test("validates public API arguments consistently", function()
  h.eq(false, pcall(rb.invalidate, 1.5))
  h.eq(false, pcall(rb.invalidate, -1))
  local context_ok, context_err = pcall(rb.context, "current")
  h.eq(false, context_ok)
  h.truthy(tostring(context_err):match("buffer number"))

  local opts_ok, opts_err = pcall(rb.get, "project", 1)
  h.eq(false, opts_ok)
  h.truthy(tostring(opts_err):match("opts must be a table"))

  local mixed_ok, mixed_err = pcall(rb.get, "project", { path = "/tmp/file", bufnr = 1 })
  h.eq(false, mixed_ok)
  h.truthy(tostring(mixed_err):match("mutually exclusive"))
end)

test("does not expose mutable internal configuration from setup", function()
  local configured = rb.setup()
  configured.cache.enabled = false
  h.eq(true, require("rootbridge.config").get().cache.enabled)
end)
