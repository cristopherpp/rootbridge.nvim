local M = {}

local defaults = {
  project = {
    strategy = { "package", "workspace", "repository", "buffer", "cwd" },
  },
  markers = {
    workspace = {},
    package = {},
  },
  cache = { enabled = true },
  integrations = {
    telescope = true,
    ["fzf-lua"] = true,
    snacks = true,
  },
}

local values = vim.deepcopy(defaults)
local valid_strategy = {
  package = true,
  workspace = true,
  repository = true,
  lsp = true,
  buffer = true,
  cwd = true,
}

local function list_of_strings(value, name, allow_empty)
  if type(value) ~= "table" or not vim.islist(value) or (not allow_empty and #value == 0) then
    error(name .. " must be " .. (allow_empty and "a list" or "a non-empty list"), 3)
  end
  for index, item in ipairs(value) do
    if type(item) ~= "string" or item == "" then
      error(("%s[%d] must be a non-empty string"):format(name, index), 3)
    end
  end
end

local function expect_table(value, name)
  if type(value) ~= "table" then
    error("rootbridge.setup: " .. name .. " must be a table", 3)
  end
end

---@param opts? table
---@return table
function M.setup(opts)
  if opts ~= nil and type(opts) ~= "table" then
    error("rootbridge.setup: expected a table", 2)
  end
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  expect_table(merged.project, "project")
  expect_table(merged.markers, "markers")
  expect_table(merged.cache, "cache")
  expect_table(merged.integrations, "integrations")
  list_of_strings(merged.project.strategy, "project.strategy", false)
  for _, item in ipairs(merged.project.strategy) do
    if not valid_strategy[item] then
      error("rootbridge.setup: unknown project strategy '" .. item .. "'", 2)
    end
  end
  list_of_strings(merged.markers.workspace, "markers.workspace", true)
  list_of_strings(merged.markers.package, "markers.package", true)
  if type(merged.cache.enabled) ~= "boolean" then
    error("rootbridge.setup: cache.enabled must be boolean", 2)
  end
  for _, integration in ipairs({ "telescope", "fzf-lua", "snacks" }) do
    if type(merged.integrations[integration]) ~= "boolean" then
      error("rootbridge.setup: integrations." .. integration .. " must be boolean", 2)
    end
  end
  values = merged
  return values
end

---@return table
function M.get()
  return values
end

---@return table
function M.defaults()
  return vim.deepcopy(defaults)
end

return M
