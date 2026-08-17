local h = require("tests.helpers")

test("keeps optional picker adapters dependency-free", function()
  h.eq(nil, package.loaded["telescope"])
  h.eq(nil, package.loaded["fzf-lua"])
  h.eq(nil, package.loaded["snacks"])
  for _, module in ipairs({ "telescope", "fzf_lua", "snacks" }) do
    local adapter = require("rootbridge.integrations." .. module)
    local ok, err = adapter.files("project")
    h.eq(false, ok)
    h.truthy(type(err) == "string" and err ~= "")
  end
end)

test("honors disabled optional integrations", function()
  local rb = require("rootbridge")
  rb.setup({ integrations = { telescope = false, ["fzf-lua"] = false, snacks = false } })
  local ok, err = require("rootbridge.integrations.telescope").grep("project")
  h.eq(false, ok)
  h.truthy(err:match("disabled"))
  rb.setup()
end)
