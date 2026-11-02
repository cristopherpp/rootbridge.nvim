local M = {}

local health = vim.health

function M.check()
  require("rootbridge")._bootstrap()
  health.start("RootBridge")
  if vim.fn.has("nvim-0.11") == 1 then
    health.ok("Neovim >= 0.11 is supported")
  else
    health.error("Neovim >= 0.11 is required")
  end

  local resolvers = require("rootbridge.resolver").list()
  if #resolvers > 0 then
    health.ok(("%d core/custom resolvers registered"):format(#resolvers))
  else
    health.error("No resolvers registered; check plugin loading")
  end

  local cfg = require("rootbridge.config").get()
  health.ok("Configuration is valid")
  health.ok("Cache is " .. (cfg.cache.enabled and "enabled" or "disabled"))
  local stats = require("rootbridge.cache").stats()
  health.info(("Cache: %d entries, %d hits, %d misses"):format(stats.entries, stats.hits, stats.misses))

  health.info(("Cache limit: %d; evictions: %d"):format(stats.max_entries, stats.evictions))
  health.info("Scope policies: " .. table.concat(vim.tbl_keys(cfg.scopes), ", "))
  health.info(
    ("Workspace discovery limits: %d packages, %d entries, depth %d"):format(
      cfg.workspace.max_packages,
      cfg.workspace.max_entries,
      cfg.workspace.max_depth
    )
  )
  for _, diagnostic in ipairs(require("rootbridge").context().metadata.diagnostics) do
    health.warn(("Resolver %s: %s"):format(diagnostic.resolver, diagnostic.message))
  end

  local integration_paths = {
    telescope = "lua/telescope/init.lua",
    ["fzf-lua"] = "lua/fzf-lua/init.lua",
    snacks = "lua/snacks/init.lua",
  }
  for _, integration in ipairs({ "telescope", "fzf-lua", "snacks" }) do
    local enabled = cfg.integrations[integration] ~= false
    local found = #vim.api.nvim_get_runtime_file(integration_paths[integration], false) > 0
    local state = found and "available" or "not installed"
    health.info(("%s integration %s (%s)"):format(integration, enabled and "enabled" or "disabled", state))
  end

  for _, diagnostic in ipairs(require("rootbridge.resolver").diagnostics()) do
    health.warn(("Resolver %s: %s"):format(diagnostic.resolver, diagnostic.message))
  end
end

return M
