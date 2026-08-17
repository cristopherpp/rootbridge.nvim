local common = require("rootbridge.resolvers.common")
local path = require("rootbridge.path")

local uv = vim.uv or vim.loop

return {
  name = "git",
  kinds = { "repository" },
  resolve = function(source)
    local results = {}
    for directory, marker_path in common.find(source, ".git") do
      local stat = uv.fs_stat(marker_path)
      local reason
      if stat and stat.type == "directory" then
        reason = "found Git directory"
      elseif stat and stat.type == "file" then
        local contents = path.read(marker_path, 4096)
        if contents and contents:match("^gitdir:%s*.+") then
          reason = "found Git gitfile"
        end
      end
      if reason then
        results[#results + 1] = {
          kind = "repository",
          root = directory,
          marker = ".git",
          reason = reason,
        }
      end
    end
    return results
  end,
}
