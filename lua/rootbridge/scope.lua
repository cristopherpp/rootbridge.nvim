local M = {}
local kinds = { package = true, workspace = true, repository = true, buffer = true, cwd = true, lsp = true }

function M.validate(operation, opts)
  if type(operation) ~= "string" or not require("rootbridge.config").get().scopes[operation] then
    error("rootbridge.scope: unknown operation '" .. tostring(operation) .. "'", 3)
  end
  if opts ~= nil and type(opts) ~= "table" then
    error("rootbridge.scope: opts must be a table", 3)
  end
  if opts and opts.breadth ~= nil and not kinds[opts.breadth] then
    error("rootbridge.scope: unsupported breadth", 3)
  end
end

function M.explain(context, operation, opts)
  M.validate(operation, opts)
  local policy = vim.deepcopy(require("rootbridge.config").get().scopes[operation])
  local effective = opts and opts.breadth and { opts.breadth } or policy
  local result = {
    operation = operation,
    policy = policy,
    effective_policy = vim.deepcopy(effective),
    evidence = {},
    attempts = {},
    path = context.path,
    bufnr = context.bufnr,
  }
  for _, kind in ipairs(effective) do
    local root
    if kind == "buffer" then
      root = context.directory
    elseif kind == "cwd" then
      root = context.metadata.cwd
    elseif kind == "lsp" then
      root = require("rootbridge.lsp").select(context.directory, context.roots.lsp)
    else
      root = context.roots[kind]
    end
    result.attempts[#result.attempts + 1] =
      { kind = kind, root = root, reason = not root and "root unavailable" or nil }
    if root then
      result.root, result.kind = root, kind
      for _, evidence in ipairs(context.evidence) do
        if evidence.kind == kind and evidence.root == root then
          result.evidence[#result.evidence + 1] = vim.deepcopy(evidence)
        end
      end
      if #result.evidence == 0 then
        result.evidence[1] = {
          kind = kind,
          root = root,
          reason = kind == "lsp" and "attached LSP ancestor" or "explicit " .. kind .. " fallback",
        }
      end
      if #result.attempts > 1 then
        result.fallback_reason = "earlier policy roots unavailable"
      end
      return result
    end
  end
  result.fallback_reason = "no requested root available"
  return result
end
return M
