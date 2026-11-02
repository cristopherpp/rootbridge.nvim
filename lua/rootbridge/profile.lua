local M = {}
local path = require("rootbridge.path")
local metadata = require("rootbridge.metadata")
local specs = {
  { "package.json", "javascript", "json" },
  { "deno.json", "javascript", "json", "deno" },
  { "deno.jsonc", "javascript" },
  { "Cargo.toml", "rust", "toml", "cargo" },
  { "go.mod", "go", "text", "go" },
  { "pyproject.toml", "python", "toml" },
  { "composer.json", "php", "json", "composer" },
  { "mix.exs", "elixir", nil, "mix" },
  { "pom.xml", "java", nil, "maven" },
  { "build.gradle", "java", nil, "gradle" },
  { "build.gradle.kts", "java/kotlin", nil, "gradle" },
  { "CMakePresets.json", "c/c++", "json" },
  { "meson.build", "c/c++" },
  { "MODULE.bazel", "bazel" },
  { "WORKSPACE", "bazel" },
  { "WORKSPACE.bazel", "bazel" },
}
local locks = {
  javascript = {
    ["pnpm-lock.yaml"] = "pnpm",
    ["package-lock.json"] = "npm",
    ["npm-shrinkwrap.json"] = "npm",
    ["yarn.lock"] = "yarn",
    ["bun.lock"] = "bun",
    ["bun.lockb"] = "bun",
    ["deno.lock"] = "deno",
  },
  python = { ["uv.lock"] = "uv", ["poetry.lock"] = "poetry", ["Pipfile.lock"] = "pipenv" },
}

function M.for_context(context)
  local root = context.roots.package or context.roots.workspace
  local result = {
    root = root,
    roots = vim.deepcopy(context.roots),
    manifests = {},
    ecosystems = {},
    scripts = {},
    evidence = {},
    metadata = {},
    diagnostics = {},
  }
  if not root then
    return result
  end
  for _, spec in ipairs(specs) do
    local file = path.join(root, spec[1])
    local stat = vim.uv.fs_stat(file)
    if stat and stat.type == "file" then
      local data, err
      if spec[3] then
        data, err = metadata[spec[3]](file)
      end
      if err then
        result.diagnostics[#result.diagnostics + 1] = { file = file, message = err }
      else
        result.manifests[#result.manifests + 1] = spec[1]
        if not vim.tbl_contains(result.ecosystems, spec[2]) then
          result.ecosystems[#result.ecosystems + 1] = spec[2]
        end
        result.evidence[#result.evidence + 1] = { file = file, reason = "ecosystem manifest", ecosystem = spec[2] }
        result.metadata[spec[1]] = data
        local identity = data
        if spec[3] == "toml" then
          identity = data.package or data.project or data["tool.poetry"]
        end
        if type(identity) == "table" and type(identity.name) == "string" then
          result.name = result.name or identity.name
        end
        if spec[1] == "go.mod" and data then
          result.name = result.name or data:match("^%s*module%s+([^%s]+)")
        end
        if spec[1] == "package.json" or spec[1] == "composer.json" then
          if type(data.scripts) == "table" then
            for name, command in pairs(data.scripts) do
              if type(name) == "string" and type(command) == "string" then
                result.scripts[name] = command
              end
            end
          end
          if type(data.packageManager) == "string" then
            local manager = data.packageManager:match("^([%w-]+)@%S+$")
            if vim.tbl_contains({ "npm", "pnpm", "yarn", "bun" }, manager) then
              result.package_manager = manager
              result.evidence[#result.evidence + 1] =
                { file = file, reason = "packageManager field", package_manager = manager }
            end
          end
        end
        if spec[4] and not result.package_manager then
          result.package_manager = spec[4]
          result.evidence[#result.evidence + 1] =
            { file = file, reason = "ecosystem tool manifest", package_manager = spec[4] }
        end
      end
    end
  end
  result.ecosystem = #result.ecosystems == 1 and result.ecosystems[1] or (#result.ecosystems > 1 and "mixed" or nil)
  if result.ecosystem == "mixed" then
    result.package_manager = nil
  end
  if not result.package_manager and locks[result.ecosystem] then
    local seen = {}
    for _, directory in ipairs({ root, context.roots.workspace or root, context.roots.repository or root }) do
      if not seen[directory] and path.is_ancestor(root, directory) then
        seen[directory] = true
        local managers = {}
        for lock, manager in pairs(locks[result.ecosystem]) do
          local file = path.join(directory, lock)
          local stat = vim.uv.fs_stat(file)
          if stat and stat.type == "file" then
            managers[manager] = true
            result.evidence[#result.evidence + 1] = { file = file, reason = "lockfile", package_manager = manager }
          end
        end
        local names = vim.tbl_keys(managers)
        if #names == 1 then
          result.package_manager = names[1]
          break
        end
        if #names > 1 then
          result.diagnostics[#result.diagnostics + 1] = { message = "conflicting lockfiles", file = directory }
          break
        end
      end
    end
  end
  return result
end
return M
