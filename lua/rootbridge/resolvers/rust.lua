local common = require("rootbridge.resolvers.common")

return {
  name = "rust",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = {}
    for directory, manifest in common.find(source, "Cargo.toml") do
      local contents = require("rootbridge.metadata").toml(manifest)
      if contents then
        if contents.workspace then
          results[#results + 1] = {
            kind = "workspace",
            root = directory,
            marker = "Cargo.toml",
            reason = "Cargo.toml contains [workspace]",
          }
        end
        if contents.package then
          results[#results + 1] = {
            kind = "package",
            root = directory,
            marker = "Cargo.toml",
            reason = "Cargo.toml contains [package]",
          }
        end
      else
        common.diagnostic(source, "rust", "unable to read " .. manifest)
      end
    end
    return results
  end,
}
