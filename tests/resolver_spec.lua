local h = require("tests.helpers")
local rb = require("rootbridge")

test("accepts defensive custom resolvers", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "file.custom"), "")
  local ok = rb.register_resolver({
    name = "test-custom",
    kinds = { "package" },
    resolve = function(source)
      return { kind = "package", root = source.directory, marker = "virtual", reason = "test resolver" }
    end,
  })
  h.truthy(ok)
  h.eq(root, rb.resolve(file).roots.package)
end)

test("contains errors from custom resolvers", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "file.broken"), "")
  local ok = rb.register_resolver({
    name = "test-broken",
    kinds = { "workspace" },
    resolve = function()
      error("intentional failure")
    end,
  })
  h.truthy(ok)
  local call_ok, context = pcall(rb.resolve, file)
  h.truthy(call_ok)
  h.truthy(#context.metadata.diagnostics >= 1)
end)

test("contains invalid custom resolver return values", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "file.invalid"), "")
  local ok = rb.register_resolver({
    name = "test-invalid-return",
    kinds = { "package" },
    resolve = function()
      return 42
    end,
  })
  h.truthy(ok)
  local call_ok, context = pcall(rb.resolve, file)
  h.truthy(call_ok)
  local found = false
  for _, diagnostic in ipairs(context.metadata.diagnostics) do
    found = found or diagnostic.resolver == "test-invalid-return"
  end
  h.truthy(found)
end)

test("rejects duplicate and invalid resolvers", function()
  local ok, err = rb.register_resolver({ name = "git", kinds = { "repository" }, resolve = function() end })
  h.eq(false, ok)
  h.truthy(err:match("already registered"))
  local map_ok = rb.register_resolver({
    name = "invalid-kinds-map",
    kinds = { only = "package" },
    resolve = function() end,
  })
  h.eq(false, map_ok)
end)
