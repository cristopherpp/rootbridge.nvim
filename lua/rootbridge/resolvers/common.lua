local path = require("rootbridge.path")

local M = {}
local uv = vim.uv or vim.loop

local function find_uncached(directory, marker)
  local matches = {}
  for ancestor in path.ancestors(directory) do
    local candidate = path.join(ancestor, marker)
    if path.exists(candidate) then
      matches[#matches + 1] = { ancestor, candidate }
    end
  end
  return matches
end

local function find_cached(directory, marker)
  local cache = require("rootbridge.cache")
  local key = "marker:" .. directory .. ":" .. marker
  local cached, hit = cache.get(key)
  if hit then
    return cached
  end

  local matches = {}
  local candidate = path.join(directory, marker)
  if path.exists(candidate) then
    matches[#matches + 1] = { directory, candidate }
  end
  local parent = vim.fs.dirname(directory)
  if parent and parent ~= directory then
    vim.list_extend(matches, find_cached(parent, marker))
  end
  cache.set(key, matches)
  return matches
end

---@param source table
---@param marker string
---@return fun(): string|nil, string|nil
function M.find(source, marker)
  local matches
  if require("rootbridge.config").get().cache.enabled then
    matches = find_cached(source.directory, marker)
  else
    matches = find_uncached(source.directory, marker)
  end
  local index = 0
  return function()
    index = index + 1
    local match = matches[index]
    return match and match[1] or nil, match and match[2] or nil
  end
end

---@param source table
---@param marker string
---@param kind string
---@param reason? string
---@return table
function M.markers(source, marker, kind, reason)
  local results = {}
  for directory, marker_path in M.find(source, marker) do
    local stat = uv.fs_stat(marker_path)
    if stat and stat.type == "file" then
      results[#results + 1] = {
        kind = kind,
        root = directory,
        marker = marker,
        reason = reason or "found " .. marker,
      }
    end
  end
  return results
end

---@param file string
---@return table|nil, string|nil
function M.json(file)
  local data, err = path.read(file, 1024 * 1024)
  if not data then
    return nil, err
  end
  local ok, decoded = pcall(vim.json.decode, data)
  if not ok or type(decoded) ~= "table" or vim.islist(decoded) then
    return nil, ok and "JSON value is not an object" or tostring(decoded)
  end
  return decoded
end

---@param results table
---@param extra table
function M.extend(results, extra)
  vim.list_extend(results, extra)
end

---@param source table
---@param resolver string
---@param message string
function M.diagnostic(source, resolver, message)
  source.diagnostics[#source.diagnostics + 1] = { resolver = resolver, message = message }
end

return M
