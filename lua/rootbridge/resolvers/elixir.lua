local common = require("rootbridge.resolvers.common")

return {
  name = "elixir",
  kinds = { "package" },
  resolve = function(source)
    return common.markers(source, "mix.exs", "package")
  end,
}
