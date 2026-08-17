local M = {}

local entries = {}
local hits = 0
local misses = 0

---@param key string
---@return any, boolean
function M.get(key)
  local value = entries[key]
  if value == nil then
    misses = misses + 1
    return nil, false
  end
  hits = hits + 1
  return vim.deepcopy(value), true
end

---@param key string
---@param value any
function M.set(key, value)
  entries[key] = vim.deepcopy(value)
end

---@param prefix? string
function M.invalidate(prefix)
  if not prefix then
    entries = {}
    return
  end
  for key in pairs(entries) do
    if key:sub(1, #prefix) == prefix then
      entries[key] = nil
    end
  end
end

---@return table
function M.stats()
  return { entries = vim.tbl_count(entries), hits = hits, misses = misses }
end

function M.reset()
  entries = {}
  hits, misses = 0, 0
end

return M
