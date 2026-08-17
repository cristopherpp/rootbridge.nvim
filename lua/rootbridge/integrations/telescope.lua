local M = {}

local function root(kind)
  return require("rootbridge").get(kind) or vim.fn.getcwd()
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.files(kind, opts)
  if require("rootbridge.config").get().integrations.telescope == false then
    return false, "telescope integration is disabled"
  end
  local ok, builtin = pcall(require, "telescope.builtin")
  if not ok then
    return false, "telescope.nvim is not installed"
  end
  builtin.find_files(vim.tbl_extend("force", opts or {}, { cwd = root(kind or "project") }))
  return true
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.grep(kind, opts)
  if require("rootbridge.config").get().integrations.telescope == false then
    return false, "telescope integration is disabled"
  end
  local ok, builtin = pcall(require, "telescope.builtin")
  if not ok then
    return false, "telescope.nvim is not installed"
  end
  builtin.live_grep(vim.tbl_extend("force", opts or {}, { cwd = root(kind or "project") }))
  return true
end

return M
