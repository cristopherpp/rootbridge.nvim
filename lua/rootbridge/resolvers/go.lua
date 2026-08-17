local common = require("rootbridge.resolvers.common")

return {
  name = "go",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = common.markers(source, "go.mod", "package")
    common.extend(results, common.markers(source, "go.work", "workspace"))
    return results
  end,
}
