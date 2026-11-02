local M = {}

local root_kinds = { "project", "package", "workspace", "repository" }
local valid_root_kind = { project = true, package = true, workspace = true, repository = true }

local function display(value)
  return value or "—"
end

local function inspector_lines(context)
  local lines = {
    "RootBridge",
    "",
    "Buffer",
    "  " .. display(context.path),
    "  real: " .. display(context.metadata.real_path),
    "",
    "Roots",
  }
  for _, kind in ipairs(root_kinds) do
    lines[#lines + 1] = ("  %-12s %s"):format(kind, display(context.roots[kind]))
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "LSP"
  if #context.roots.lsp == 0 then
    lines[#lines + 1] = "  (none attached)"
  else
    for _, item in ipairs(context.roots.lsp) do
      lines[#lines + 1] = ("  %-12s %s"):format(item.client_name, item.root)
      for _, folder in ipairs(item.workspace_folders or {}) do
        lines[#lines + 1] = "    workspace  " .. folder
      end
    end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Evidence"
  for _, item in ipairs(context.evidence) do
    local marker = item.marker and (" (" .. item.marker .. ")") or ""
    local selected = item.selected and "*" or " "
    lines[#lines + 1] = (" %s%-11s %s%s"):format(selected, item.kind, item.root, marker)
    lines[#lines + 1] = ("    %s: %s"):format(item.resolver, item.reason)
  end
  if #context.metadata.diagnostics > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Diagnostics"
    for _, item in ipairs(context.metadata.diagnostics) do
      lines[#lines + 1] = ("  %s: %s"):format(item.resolver, item.message)
    end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Profile"
  local profile = require("rootbridge.profile").for_context(context)
  lines[#lines + 1] = "  name: " .. display(profile.name)
  lines[#lines + 1] = "  ecosystem: " .. display(profile.ecosystem)
  lines[#lines + 1] = "  package manager: " .. display(profile.package_manager)
  for _, item in ipairs(profile.evidence) do
    lines[#lines + 1] = "  " .. item.reason .. ": " .. item.file
  end
  for _, item in ipairs(profile.diagnostics) do
    lines[#lines + 1] = "  " .. item.message .. ": " .. display(item.file)
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Operation scopes"
  local operations = vim.tbl_keys(require("rootbridge.config").get().scopes)
  table.sort(operations)
  for _, operation in ipairs(operations) do
    local decision = require("rootbridge.scope").explain(context, operation)
    lines[#lines + 1] = ("  %s: %s [%s]"):format(operation, display(decision.root), display(decision.kind))
    lines[#lines + 1] = "    policy: " .. table.concat(decision.policy, " > ")
    if decision.fallback_reason then
      lines[#lines + 1] = "    " .. decision.fallback_reason
    end
    for _, evidence in ipairs(decision.evidence) do
      lines[#lines + 1] = "    " .. evidence.reason
    end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Cache"
  lines[#lines + 1] = "  " .. (context.metadata.cached and "hit" or "miss")
  local stats = require("rootbridge.cache").stats()
  lines[#lines + 1] = ("  %d/%d entries; %d hits; %d misses; %d evictions"):format(
    stats.entries,
    stats.max_entries,
    stats.hits,
    stats.misses,
    stats.evictions
  )
  return lines
end

local function inspect()
  local lines = inspector_lines(require("rootbridge").context())
  local width = 40
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  width = math.min(width + 2, math.max(1, vim.o.columns - 4))
  local height = math.min(#lines, math.max(1, vim.o.lines - 4))
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].bufhidden = "wipe"
  vim.bo[buffer].filetype = "rootbridge"
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.bo[buffer].modifiable = false
  local window = vim.api.nvim_open_win(buffer, true, {
    relative = "editor",
    style = "minimal",
    border = "rounded",
    title = " RootBridge ",
    title_pos = "center",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
  })
  vim.wo[window].wrap = false
  vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = buffer, silent = true, nowait = true })
  vim.keymap.set("n", "<Esc>", "<Cmd>close<CR>", { buffer = buffer, silent = true, nowait = true })
end

function M.setup()
  vim.api.nvim_create_user_command("RootBridge", inspect, { desc = "Inspect the current RootBridge context" })
  vim.api.nvim_create_user_command("RootBridgeRoot", function(opts)
    local kind = opts.args ~= "" and opts.args or "project"
    if not valid_root_kind[kind] then
      error("RootBridgeRoot: expected project, package, workspace, or repository")
    end
    local root = require("rootbridge").get(kind)
    if root then
      vim.api.nvim_echo({ { root } }, false, {})
    else
      vim.notify("RootBridge: no " .. kind .. " root", vim.log.levels.INFO)
    end
  end, {
    nargs = "?",
    desc = "Print a RootBridge root",
    complete = function()
      return root_kinds
    end,
  })
  vim.api.nvim_create_user_command("RootBridgeInvalidate", function()
    local rb = require("rootbridge")
    rb.invalidate(0)
    rb.context()
    vim.notify("RootBridge: current buffer cache invalidated", vim.log.levels.INFO)
  end, { desc = "Invalidate the current RootBridge context" })
end

M._inspector_lines = inspector_lines

return M
