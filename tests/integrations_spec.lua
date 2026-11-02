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

test("existing picker adapters retain root-kind and option forwarding", function()
  local rb = require("rootbridge")
  local root = h.tempdir()
  h.file(h.join(root, "package.json"), '{"name":"web"}')
  local buffer = vim.api.nvim_create_buf(false, false)
  vim.api.nvim_buf_set_name(buffer, h.join(root, "index.js"))
  vim.api.nvim_set_current_buf(buffer)
  local captured
  local callback = function(opts)
    captured = opts
  end
  local stubs = {
    ["telescope.builtin"] = { find_files = callback, live_grep = callback },
    ["fzf-lua"] = { files = callback, live_grep = callback },
    snacks = { picker = { files = callback, grep = callback } },
  }
  local originals = {}
  for name, value in pairs(stubs) do
    originals[name] = package.loaded[name]
    package.loaded[name] = value
  end
  local ok, err = pcall(function()
    for _, name in ipairs({ "telescope", "fzf_lua", "snacks" }) do
      for _, action in ipairs({ "files", "grep" }) do
        h.eq(true, require("rootbridge.integrations." .. name)[action]("package", { hidden = true }))
        h.eq(root, captured.cwd)
        h.eq(true, captured.hidden)
      end
    end
    h.eq(root, rb.scope("search"))
  end)
  for name in pairs(stubs) do
    package.loaded[name] = originals[name]
  end
  vim.api.nvim_buf_delete(buffer, { force = true })
  h.truthy(ok, tostring(err))
end)
