local M = {}

local names = {
  "git",
  "javascript",
  "rust",
  "go",
  "python",
  "php",
  "elixir",
  "java",
  "bazel",
  "cmake",
  "configured",
}

local loaded = false

function M.register_all()
  if loaded then
    return
  end
  local registry = require("rootbridge.resolver")
  for _, name in ipairs(names) do
    local ok, err = registry.register(require("rootbridge.resolvers." .. name))
    if not ok then
      error("failed to register built-in resolver: " .. err)
    end
  end
  loaded = true
end

return M
