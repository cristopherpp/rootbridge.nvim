local common = require("rootbridge.resolvers.common")

return {
  name = "python",
  kinds = { "package" },
  resolve = function(source)
    return common.markers(source, "pyproject.toml", "package")
  end,
}
