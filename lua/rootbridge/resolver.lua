local M = {}

local resolvers = {}
local by_name = {}
local diagnostics = {}

local valid_kind = { repository = true, workspace = true, package = true }
local path = require("rootbridge.path")

local function record_diagnostic(target, resolver_name, message)
  local diagnostic = { resolver = resolver_name, message = message }
  target[#target + 1] = diagnostic
  for _, existing in ipairs(diagnostics) do
    if existing.resolver == resolver_name and existing.message == message then
      return
    end
  end
  diagnostics[#diagnostics + 1] = diagnostic
end

---@class RootBridgeResolver
---@field name string
---@field kinds string[]
---@field resolve fun(source: table): table|nil

---@param spec RootBridgeResolver
---@return boolean, string|nil
function M.register(spec)
  if type(spec) ~= "table" then
    return false, "resolver must be a table"
  end
  if type(spec.name) ~= "string" or spec.name == "" then
    return false, "resolver.name must be a non-empty string"
  end
  if by_name[spec.name] then
    return false, "resolver '" .. spec.name .. "' is already registered"
  end
  if type(spec.kinds) ~= "table" or not vim.islist(spec.kinds) or #spec.kinds == 0 then
    return false, "resolver.kinds must be a non-empty list"
  end
  for _, kind in ipairs(spec.kinds) do
    if not valid_kind[kind] then
      return false, "unsupported resolver kind '" .. tostring(kind) .. "'"
    end
  end
  if type(spec.resolve) ~= "function" then
    return false, "resolver.resolve must be a function"
  end
  local registered = {
    name = spec.name,
    kinds = vim.deepcopy(spec.kinds),
    resolve = spec.resolve,
  }
  by_name[registered.name] = registered
  resolvers[#resolvers + 1] = registered
  return true
end

---@param source table
---@return table, table
function M.run(source)
  local candidates = {}
  local run_diagnostics = {}
  source.diagnostics = {}
  for _, spec in ipairs(resolvers) do
    local ok, result = pcall(spec.resolve, source)
    if not ok then
      record_diagnostic(run_diagnostics, spec.name, tostring(result))
    elseif result ~= nil then
      if type(result) ~= "table" then
        record_diagnostic(run_diagnostics, spec.name, "resolver returned a non-table value")
      else
        local results = result.kind and { result } or result
        for _, candidate in ipairs(results) do
          local valid_candidate = false
          if
            type(candidate) == "table"
            and vim.tbl_contains(spec.kinds, candidate.kind)
            and type(candidate.root) == "string"
          then
            candidate.root = path.normalize(candidate.root)
            valid_candidate = candidate.root ~= nil
          end
          if valid_candidate then
            candidate.resolver = spec.name
            candidate.marker = type(candidate.marker) == "string" and candidate.marker or nil
            candidate.reason = type(candidate.reason) == "string" and candidate.reason
              or ((candidate.marker and "found " .. candidate.marker) or "resolver match")
            candidates[#candidates + 1] = candidate
          else
            record_diagnostic(run_diagnostics, spec.name, "resolver returned an invalid candidate")
          end
        end
      end
    end
  end
  for _, diagnostic in ipairs(source.diagnostics) do
    if
      type(diagnostic) == "table"
      and type(diagnostic.resolver) == "string"
      and type(diagnostic.message) == "string"
    then
      run_diagnostics[#run_diagnostics + 1] = diagnostic
    end
  end
  return candidates, run_diagnostics
end

---@return RootBridgeResolver[]
function M.list()
  return vim.deepcopy(resolvers)
end

---@return table[]
function M.diagnostics()
  return vim.deepcopy(diagnostics)
end

function M._reset()
  resolvers, by_name, diagnostics = {}, {}, {}
end

return M
