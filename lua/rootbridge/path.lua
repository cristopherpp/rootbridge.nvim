local M = {}

local uv = vim.uv or vim.loop
local is_windows = vim.fn.has("win32") == 1

local function absolute(path)
  if vim.fs.abspath then
    return vim.fs.abspath(path)
  end
  return vim.fn.fnamemodify(path, ":p")
end

local function lexical_equal(left, right)
  if is_windows then
    return left:lower() == right:lower()
  end
  return left == right
end

local function lexical_is_ancestor(child, parent)
  if is_windows then
    child, parent = child:lower(), parent:lower()
  end
  local prefix = parent:sub(-1) == "/" and parent or parent .. "/"
  return child == parent or child:sub(1, #prefix) == prefix
end

local function normalized_realpath(value)
  local real = uv.fs_realpath(value)
  return real and vim.fs.normalize(real) or nil
end

---@param path string|nil
---@return string|nil
function M.normalize(path)
  if type(path) ~= "string" or path == "" or M.is_uri(path) or path:find("\0", 1, true) then
    return nil
  end
  local ok, value = pcall(function()
    return vim.fs.normalize(absolute(path))
  end)
  return ok and value or nil
end

---@param value string|nil
---@return boolean
function M.is_uri(value)
  return type(value) == "string" and value:match("^%a[%w+.-]*://") ~= nil
end

---@param left string|nil
---@param right string|nil
---@return boolean
function M.equal(left, right)
  left, right = M.normalize(left), M.normalize(right)
  if not left or not right then
    return false
  end
  if lexical_equal(left, right) then
    return true
  end
  local real_left, real_right = normalized_realpath(left), normalized_realpath(right)
  return real_left ~= nil and real_right ~= nil and lexical_equal(real_left, real_right)
end

---@param ... string
---@return string
function M.join(...)
  return vim.fs.joinpath(...)
end

---@param path string
---@return boolean
function M.exists(path)
  return uv.fs_stat(path) ~= nil
end

---@param path string
---@return boolean
function M.is_dir(path)
  local stat = uv.fs_stat(path)
  return stat ~= nil and stat.type == "directory"
end

---@param path string|nil
---@return string|nil
function M.directory(path)
  local normalized = M.normalize(path)
  if not normalized then
    return nil
  end
  if M.is_dir(normalized) then
    return normalized
  end
  return vim.fs.dirname(normalized)
end

---@param start string|nil
---@return fun(): string|nil
function M.ancestors(start)
  local current = M.normalize(start)
  local done = false
  return function()
    if done or not current then
      return nil
    end
    local result = current
    local parent = vim.fs.dirname(current)
    if not parent or parent == current then
      done = true
    else
      current = parent
    end
    return result
  end
end

---@param child string|nil
---@param parent string|nil
---@return boolean
function M.is_ancestor(child, parent)
  child, parent = M.normalize(child), M.normalize(parent)
  if not child or not parent then
    return false
  end
  if lexical_is_ancestor(child, parent) then
    return true
  end
  local real_child, real_parent = normalized_realpath(child), normalized_realpath(parent)
  return real_child ~= nil and real_parent ~= nil and lexical_is_ancestor(real_child, real_parent)
end

---@param path string
---@param max_bytes? integer
---@return string|nil, string|nil
function M.read(path, max_bytes)
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= "file" then
    return nil, "not a readable file"
  end
  if max_bytes and stat.size > max_bytes then
    return nil, "file exceeds size limit"
  end
  local fd, open_err = uv.fs_open(path, "r", 438)
  if not fd then
    return nil, open_err
  end
  local data, read_err = uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  return data, read_err
end

---@param uri string|nil
---@return string|nil
function M.from_uri(uri)
  if type(uri) ~= "string" or not uri:match("^file://") then
    return nil
  end
  local ok, filename = pcall(vim.uri_to_fname, uri)
  return ok and M.normalize(filename) or nil
end

---@param path string|nil
---@return string|nil
function M.realpath(path)
  local normalized = M.normalize(path)
  return normalized and normalized_realpath(normalized) or nil
end

return M
