local M = {}

local function picker()
  local ok, snacks = pcall(require, "snacks")
  if not ok or not snacks.picker then
    return nil, "Snacks picker is not installed or enabled"
  end
  return snacks.picker
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.files(kind, opts)
  if require("rootbridge.config").get().integrations.snacks == false then
    return false, "Snacks integration is disabled"
  end
  local value, err = picker()
  if not value then
    return false, err
  end
  value.files(vim.tbl_extend("force", opts or {}, { cwd = require("rootbridge").get(kind or "project") }))
  return true
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.grep(kind, opts)
  if require("rootbridge.config").get().integrations.snacks == false then
    return false, "Snacks integration is disabled"
  end
  local value, err = picker()
  if not value then
    return false, err
  end
  value.grep(vim.tbl_extend("force", opts or {}, { cwd = require("rootbridge").get(kind or "project") }))
  return true
end

return M
