local cache = require("rootbridge.cache")
local config = require("rootbridge.config")
local lsp = require("rootbridge.lsp")
local path = require("rootbridge.path")
local registry = require("rootbridge.resolver")

local M = {}

---@class RootBridgeLspRoot
---@field client_id integer
---@field client_name string
---@field root string
---@field workspace_folders string[]|nil

---@class RootBridgeRoots
---@field repository string|nil
---@field workspace string|nil
---@field package string|nil
---@field project string|nil
---@field lsp RootBridgeLspRoot[]

---@class RootBridgeEvidence
---@field kind string
---@field root string
---@field resolver string
---@field marker string|nil
---@field reason string
---@field selected boolean

---@class RootBridgeMetadata
---@field cached boolean
---@field cache_key string
---@field project_strategy string
---@field logical_path string|nil
---@field real_path string|nil
---@field diagnostics table[]

---@class RootBridgeContext
---@field bufnr integer|nil
---@field path string|nil
---@field directory string|nil
---@field roots RootBridgeRoots
---@field metadata RootBridgeMetadata
---@field evidence RootBridgeEvidence[]

local function source_for_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    error("rootbridge.context: invalid buffer " .. tostring(bufnr), 3)
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  local buftype = vim.bo[bufnr].buftype
  local normalized = buftype == "" and name ~= "" and not path.is_uri(name) and path.normalize(name) or nil
  return {
    bufnr = bufnr,
    path = normalized,
    directory = normalized and path.directory(normalized) or nil,
  }
end

local function nearest(candidates, kind)
  local selected
  for _, candidate in ipairs(candidates) do
    if candidate.kind == kind and (not selected or #candidate.root > #selected.root) then
      selected = candidate
    end
  end
  return selected
end

local function lsp_project_root(directory, roots)
  local choices = {}
  for _, item in ipairs(roots) do
    choices[#choices + 1] = item.root
    vim.list_extend(choices, item.workspace_folders or {})
  end
  table.sort(choices, function(a, b)
    if #a == #b then
      return a < b
    end
    return #a > #b
  end)
  for _, root in ipairs(choices) do
    if not directory or path.is_ancestor(directory, root) then
      return root
    end
  end
  return choices[1]
end

local function project_root(roots, directory, cwd)
  for _, strategy in ipairs(config.get().project.strategy) do
    local value
    if strategy == "buffer" then
      value = directory
    elseif strategy == "cwd" then
      value = cwd
    elseif strategy == "lsp" then
      value = lsp_project_root(directory, roots.lsp)
    else
      value = roots[strategy]
    end
    if value then
      return value, strategy
    end
  end
  return cwd, "cwd"
end

local function cache_key(source, lsp_roots, cwd)
  if source.bufnr then
    return ("buffer:%d:%s:%s:%s"):format(source.bufnr, source.path or "", cwd or "", lsp.signature(lsp_roots))
  end
  return ("path:%s:%s"):format(source.path or source.directory or "", cwd or "")
end

local function observe(value)
  local ok, events = pcall(require, "rootbridge.events")
  if ok then
    events.observe(value)
  end
end

local function build(source)
  local lsp_roots = source.bufnr and lsp.roots(source.bufnr) or {}
  local cwd = path.normalize(vim.fn.getcwd())
  local key = cache_key(source, lsp_roots, cwd)
  if config.get().cache.enabled then
    local cached, hit = cache.get(key)
    if hit then
      cached.metadata.cached = true
      observe(cached)
      return cached
    end
  end

  local candidates, diagnostics = {}, {}
  if source.directory then
    candidates, diagnostics = registry.run(source)
  end
  local repository = nearest(candidates, "repository")
  local workspace = nearest(candidates, "workspace")
  local package = nearest(candidates, "package")
  local roots = {
    repository = repository and repository.root or nil,
    workspace = workspace and workspace.root or nil,
    package = package and package.root or nil,
    lsp = lsp_roots,
  }
  local strategy
  roots.project, strategy = project_root(roots, source.directory, cwd)

  local evidence = {}
  for _, candidate in ipairs(candidates) do
    evidence[#evidence + 1] = {
      kind = candidate.kind,
      root = candidate.root,
      resolver = candidate.resolver,
      marker = candidate.marker,
      reason = candidate.reason,
      selected = roots[candidate.kind] == candidate.root,
    }
  end
  if roots.project then
    evidence[#evidence + 1] = {
      kind = "project",
      root = roots.project,
      resolver = "project-strategy",
      reason = "selected by '" .. strategy .. "' precedence",
      selected = true,
    }
  end

  local value = {
    bufnr = source.bufnr,
    path = source.path,
    directory = source.directory,
    roots = roots,
    metadata = {
      cached = false,
      cache_key = key,
      project_strategy = strategy,
      logical_path = source.path,
      real_path = source.path and path.realpath(source.path) or nil,
      diagnostics = diagnostics,
    },
    evidence = evidence,
  }
  if config.get().cache.enabled then
    cache.set(key, value)
  end
  observe(value)
  return value
end

---@param bufnr? integer
---@return RootBridgeContext
function M.for_buffer(bufnr)
  if bufnr == nil or bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  return build(source_for_buffer(bufnr))
end

---@param target string
---@return RootBridgeContext
function M.for_path(target)
  if type(target) ~= "string" or target == "" then
    error("rootbridge.resolve: expected a non-empty path", 2)
  end
  local normalized = path.normalize(target)
  if not normalized then
    error("rootbridge.resolve: unable to normalize path", 2)
  end
  return build({ path = normalized, directory = path.directory(normalized) })
end

return M
