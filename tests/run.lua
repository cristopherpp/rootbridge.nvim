local failures = {}
local count = 0

function _G.test(name, callback)
  count = count + 1
  local ok, err = xpcall(callback, debug.traceback)
  require("tests.helpers").cleanup()
  if ok then
    print("ok " .. count .. " - " .. name)
  else
    failures[#failures + 1] = { name = name, error = err }
    print("not ok " .. count .. " - " .. name)
  end
end

require("rootbridge").setup()
for _, spec in ipairs({
  "tests.path_spec",
  "tests.api_spec",
  "tests.context_spec",
  "tests.ecosystems_spec",
  "tests.cache_spec",
  "tests.events_spec",
  "tests.ux_spec",
  "tests.integrations_spec",
  "tests.security_spec",
  "tests.correctness_spec",
  "tests.scope_spec",
  "tests.profile_spec",
  "tests.workspace_spec",
  "tests.resolver_spec",
  "tests.lsp_spec",
}) do
  require(spec)
end

if #failures > 0 then
  print(("\n%d of %d tests failed:"):format(#failures, count))
  for _, failure in ipairs(failures) do
    print("\n" .. failure.name .. "\n" .. failure.error)
  end
  vim.cmd("cquit 1")
else
  print(("\n%d tests passed"):format(count))
  vim.cmd("quit")
end
