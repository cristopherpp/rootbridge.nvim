local common = require("rootbridge.resolvers.common")
local path = require("rootbridge.path")

local function has_section(contents, section)
  local padded = "\n" .. contents .. "\n"
  return padded:match("[\r\n][ \t]*%[" .. section .. "%][ \t]*[\r\n]") ~= nil
end

return {
  name = "rust",
  kinds = { "workspace", "package" },
  resolve = function(source)
    local results = {}
    for directory, manifest in common.find(source, "Cargo.toml") do
      local contents = path.read(manifest, 1024 * 1024)
      if contents then
        if has_section(contents, "workspace") then
          results[#results + 1] = {
            kind = "workspace",
            root = directory,
            marker = "Cargo.toml",
            reason = "Cargo.toml contains [workspace]",
          }
        end
        if has_section(contents, "package") then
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
