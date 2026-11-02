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
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(args)
      if signatures[args.buf] then
        pcall(require("rootbridge").context, args.buf)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ "BufFilePre", "BufFilePost" }, {
    group = group,
    callback = function(args)
      local name = vim.api.nvim_buf_get_name(args.buf)
      if require("rootbridge.manifests").relevant(name) then
        require("rootbridge.cache").invalidate_path(require("rootbridge.path").directory(name))
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(args)
      local name = vim.api.nvim_buf_get_name(args.buf)
      if require("rootbridge.manifests").relevant(name) then
        local path = require("rootbridge.path")
        local directory = path.directory(name)
        require("rootbridge.cache").invalidate_path(directory)
        for bufnr in pairs(signatures) do
          if vim.api.nvim_buf_is_valid(bufnr) and path.is_ancestor(vim.api.nvim_buf_get_name(bufnr), directory) then
            refresh(bufnr)
          end
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("DirChanged", {
    group = group,
    callback = function()
      refresh(vim.api.nvim_get_current_buf())
    end,
  })
  vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
    group = group,
    callback = function(args)
      signatures[args.buf] = nil
      require("rootbridge.cache").invalidate("buffer:" .. args.buf .. ":")
    end,
  })
end

return M
