local common = require("rootbridge.resolvers.common")

return {
  name = "bazel",
  kinds = { "workspace" },
  resolve = function(source)
    local results = {}
    for _, marker in ipairs({ "MODULE.bazel", "WORKSPACE", "WORKSPACE.bazel" }) do
      common.extend(results, common.markers(source, marker, "workspace"))
    end
    return results
  end,
}
