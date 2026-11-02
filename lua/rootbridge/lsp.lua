local path = require("rootbridge.path")

local M = {}

local function folder_path(folder)
  if type(folder) ~= "table" then
    return nil
  end
  if folder.uri then
    return path.from_uri(folder.uri)
  end
  return path.normalize(folder.name)
end

---@param bufnr integer|nil
---@return RootBridgeLspRoot[]
function M.roots(bufnr)
  if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
    return {}
  end
  local ok, clients = pcall(vim.lsp.get_clients, { bufnr = bufnr })
  if not ok or type(clients) ~= "table" then
    return {}
  end
  local roots = {}
  for _, client in ipairs(clients) do
    local folders = {}
    local source_folders = client.workspace_folders or (client.config and client.config.workspace_folders) or {}
    source_folders = type(source_folders) == "table" and source_folders or {}
    for _, folder in ipairs(source_folders) do
      local value = folder_path(folder)
      if value and not vim.tbl_contains(folders, value) then
        folders[#folders + 1] = value
      end
    end
    table.sort(folders)
    local root = path.normalize(client.root_dir or (client.config and client.config.root_dir)) or folders[1]
    if root then
      roots[#roots + 1] = {
        client_id = client.id,
        client_name = client.name or ("client-" .. tostring(client.id)),
        root = root,
        workspace_folders = #folders > 0 and folders or nil,
      }
    end
  end
  table.sort(roots, function(a, b)
    if a.client_id == b.client_id then
      return a.root < b.root
    end
    return a.client_id < b.client_id
  end)
  return roots
end

---@param roots RootBridgeLspRoot[]
---@return string
function M.signature(roots)
  local values = {}
  for _, item in ipairs(roots) do
    values[#values + 1] = { item.client_id, item.client_name, item.root, item.workspace_folders or {} }
  end
  return vim.json.encode(values)
end

function M.select(directory, roots)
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
  return nil
end

return M
