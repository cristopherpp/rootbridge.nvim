local common = require("rootbridge.resolvers.common")

return {
  name = "native-build",
  kinds = { "package" },
  resolve = function(source)
    local results = {}
    -- Nested CMakeLists.txt files are deliberately not treated as independent packages.
    for _, marker in ipairs({ "CMakePresets.json", "meson.build" }) do
      common.extend(results, common.markers(source, marker, "package"))
    end
    return results
  end,
}
