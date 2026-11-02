local common = require("rootbridge.resolvers.common")
local metadata = require("rootbridge.metadata")
return {
  name = "native-build",
  kinds = { "package" },
  resolve = function(source)
    local results = {}
    for directory, file in common.find(source, "CMakePresets.json") do
      if metadata.json(file) then
        results[#results + 1] =
          { kind = "package", root = directory, marker = "CMakePresets.json", reason = "valid CMake presets" }
      else
        common.diagnostic(source, "native-build", "invalid CMake presets: " .. file)
      end
    end
    -- A Meson project() declaration must be the first statement. subdir build files
    -- are not independent projects. Never execute Meson code.
    for directory, file in common.find(source, "meson.build") do
      local contents = metadata.text(file)
      if contents then
        local lines = {}
        for line in (contents .. "\n"):gmatch("([^\n]*)\n") do
          lines[#lines + 1] = metadata.uncomment(line, "#")
        end
        if table.concat(lines, "\n"):match("^%s*project%s*%(") then
          results[#results + 1] =
            { kind = "package", root = directory, marker = "meson.build", reason = "Meson project declaration" }
        end
      end
    end
    return results
  end,
}
