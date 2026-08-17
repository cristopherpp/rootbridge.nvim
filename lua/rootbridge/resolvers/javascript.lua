local common = require("rootbridge.resolvers.common")

return {
  name = "javascript",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = {}
    for directory, manifest in common.find(source, "package.json") do
      local json, err = common.json(manifest)
      if json then
        results[#results + 1] = {
          kind = "package",
          root = directory,
          marker = "package.json",
          reason = "found a valid package.json",
        }
        if type(json.workspaces) == "table" then
          results[#results + 1] = {
            kind = "workspace",
            root = directory,
            marker = "package.json",
            reason = "package.json declares workspaces",
          }
        end
      else
        common.diagnostic(source, "javascript", "unable to parse " .. manifest .. ": " .. tostring(err))
      end
    end
    for _, marker in ipairs({ "pnpm-workspace.yaml", "nx.json", "lerna.json", "turbo.json" }) do
      common.extend(results, common.markers(source, marker, "workspace"))
    end
    for _, marker in ipairs({ "deno.json", "deno.jsonc" }) do
      common.extend(results, common.markers(source, marker, "package"))
    end
    return results
  end,
}
