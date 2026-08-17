local common = require("rootbridge.resolvers.common")

return {
  name = "configured-markers",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = {}
    local markers = require("rootbridge.config").get().markers
    for _, kind in ipairs({ "workspace", "package" }) do
      for _, marker in ipairs(markers[kind]) do
        common.extend(results, common.markers(source, marker, kind, "matched configured marker " .. marker))
      end
    end
    return results
  end,
}
