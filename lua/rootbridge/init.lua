local M = {}

local bootstrapped = false

function M._bootstrap()
  if bootstrapped then
    return
  end
  require("rootbridge.resolvers").register_all()
  require("rootbridge.events").setup()
  require("rootbridge.commands").setup()
  bootstrapped = true
end

---@param opts? table
function M.setup(opts)
  M._bootstrap()
  local value = require("rootbridge.config").setup(opts)
  require("rootbridge.cache").invalidate()
  return vim.deepcopy(value)
end

---@param bufnr? integer
---@return RootBridgeContext
function M.context(bufnr)
  M._bootstrap()
  if bufnr ~= nil and type(bufnr) ~= "number" then
    error("rootbridge.context: expected a buffer number or nil", 2)
  end
  return require("rootbridge.context").for_buffer(bufnr)
end

---@param target string
---@return RootBridgeContext
function M.resolve(target)
  M._bootstrap()
  return require("rootbridge.context").for_path(target)
end

---@param kind "project"|"workspace"|"package"|"repository"|"lsp"
---@param opts? { bufnr?: integer, path?: string }
---@return string|RootBridgeLspRoot[]|nil
function M.get(kind, opts)
  local valid = { project = true, workspace = true, package = true, repository = true, lsp = true }
  if not valid[kind] then
    error("rootbridge.get: unsupported root kind '" .. tostring(kind) .. "'", 2)
  end
  if opts ~= nil and type(opts) ~= "table" then
    error("rootbridge.get: opts must be a table or nil", 2)
  end
  opts = opts or {}
  if opts.path ~= nil and opts.bufnr ~= nil then
    error("rootbridge.get: opts.path and opts.bufnr are mutually exclusive", 2)
  end
  if opts.path ~= nil and type(opts.path) ~= "string" then
    error("rootbridge.get: opts.path must be a string", 2)
  end
  if opts.bufnr ~= nil and type(opts.bufnr) ~= "number" then
    error("rootbridge.get: opts.bufnr must be a buffer number", 2)
  end
  local context = opts.path and M.resolve(opts.path) or M.context(opts.bufnr)
  return context.roots[kind]
end

for _, kind in ipairs({ "project", "workspace", "package", "repository", "lsp" }) do
  local name = kind
  M[name] = function(opts)
    return M.get(name, opts)
  end
end

---@param target? integer|string
function M.invalidate(target)
  local cache = require("rootbridge.cache")
  if type(target) == "number" then
    local bufnr = target == 0 and vim.api.nvim_get_current_buf() or target
    cache.invalidate("buffer:" .. bufnr .. ":")
    cache.invalidate("marker:")
  elseif type(target) == "string" then
    local normalized = require("rootbridge.path").normalize(target)
    cache.invalidate("path:" .. (normalized or target))
    cache.invalidate("marker:")
  elseif target == nil then
    cache.invalidate()
  else
    error("rootbridge.invalidate: expected a buffer, path, or nil", 2)
  end
end

---@param bufnr? integer
---@return RootBridgeContext
function M.explain(bufnr)
  return M.context(bufnr)
end

---@param spec RootBridgeResolver
---@return boolean, string|nil
function M.register_resolver(spec)
  M._bootstrap()
  local ok, err = require("rootbridge.resolver").register(spec)
  if ok then
    M.invalidate()
  end
  return ok, err
end

return M
