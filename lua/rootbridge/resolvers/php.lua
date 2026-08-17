local common = require("rootbridge.resolvers.common")

return {
  name = "php",
  kinds = { "package" },
  resolve = function(source)
    local results = {}
    for directory, manifest in common.find(source, "composer.json") do
      local json, err = common.json(manifest)
      if json then
        results[#results + 1] = {
          kind = "package",
          root = directory,
          marker = "composer.json",
          reason = "found a valid composer.json",
        }
      else
        common.diagnostic(source, "php", "unable to parse " .. manifest .. ": " .. tostring(err))
      end
    end
    return results
  end,
}
