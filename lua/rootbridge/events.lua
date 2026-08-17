local M = {}

local signatures = {}
local group

local function refresh(bufnr)
  require("rootbridge.cache").invalidate("buffer:" .. bufnr .. ":")
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(bufnr) then
      pcall(require("rootbridge").context, bufnr)
    end
  end)
end

local function signature(context)
  local roots = context.roots
  local lsp_roots = {}
  for _, item in ipairs(roots.lsp or {}) do
    lsp_roots[#lsp_roots + 1] = {
      id = item.client_id,
      root = item.root,
      folders = item.workspace_folders,
    }
  end
  return vim.json.encode({
    path = context.path,
    repository = roots.repository,
    workspace = roots.workspace,
    package = roots.package,
    project = roots.project,
    lsp = lsp_roots,
  })
end

---@param context RootBridgeContext
function M.observe(context)
  if not context.bufnr then
    return
  end
  local value = signature(context)
  if signatures[context.bufnr] == value then
    return
  end
  signatures[context.bufnr] = value
  local event_data = vim.deepcopy({ bufnr = context.bufnr, roots = context.roots })
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(context.bufnr) then
      vim.api.nvim_exec_autocmds("User", {
        pattern = "RootBridgeChanged",
        modeline = false,
        data = event_data,
      })
    end
  end)
end

function M.forget(bufnr)
  signatures[bufnr] = nil
end

function M.setup()
  if group then
    return
  end
  group = vim.api.nvim_create_augroup("RootBridge", { clear = true })
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile", "BufFilePost", "LspAttach", "LspDetach" }, {
    group = group,
    callback = function(args)
      refresh(args.buf)
    end,
  })
  vim.api.nvim_create_autocmd("DirChanged", {
    group = group,
    callback = function()
      refresh(vim.api.nvim_get_current_buf())
    end,
  })
  vim.api.nvim_create_autocmd("BufDelete", {
    group = group,
    callback = function(args)
      signatures[args.buf] = nil
      require("rootbridge.cache").invalidate("buffer:" .. args.buf .. ":")
    end,
  })
end

return M
