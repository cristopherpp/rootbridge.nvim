local adapter = require("rootbridge.integrations.telescope")

local exports = {}
for _, kind in ipairs({ "project", "package", "workspace", "repository" }) do
  local name = kind
  exports[name .. "_files"] = function(opts)
    return adapter.files(name, opts)
  end
  exports[name .. "_grep"] = function(opts)
    return adapter.grep(name, opts)
  end
end

return require("telescope").register_extension({ exports = exports })
