local common = require("rootbridge.resolvers.common")

return {
  name = "java",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = {}
    for _, marker in ipairs({ "settings.gradle", "settings.gradle.kts" }) do
      common.extend(results, common.markers(source, marker, "workspace"))
    end
    for _, marker in ipairs({ "pom.xml", "build.gradle", "build.gradle.kts" }) do
      common.extend(results, common.markers(source, marker, "package"))
    end
    return results
  end,
}
