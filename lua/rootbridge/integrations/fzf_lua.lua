local M = {}

local function instance()
  local ok, fzf = pcall(require, "fzf-lua")
  if not ok then
    return nil, "fzf-lua is not installed"
  end
  return fzf
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.files(kind, opts)
  if require("rootbridge.config").get().integrations["fzf-lua"] == false then
    return false, "fzf-lua integration is disabled"
  end
  local fzf, err = instance()
  if not fzf then
    return false, err
  end
  fzf.files(vim.tbl_extend("force", opts or {}, { cwd = require("rootbridge").get(kind or "project") }))
  return true
end

---@param kind? string
---@param opts? table
---@return boolean, string|nil
function M.grep(kind, opts)
  if require("rootbridge.config").get().integrations["fzf-lua"] == false then
    return false, "fzf-lua integration is disabled"
  end
  local fzf, err = instance()
  if not fzf then
    return false, err
  end
  fzf.live_grep(vim.tbl_extend("force", opts or {}, { cwd = require("rootbridge").get(kind or "project") }))
  return true
end

return M
