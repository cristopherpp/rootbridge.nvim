local M = {}
M.names = {
  ".git",
  "package.json",
  "pnpm-workspace.yaml",
  "nx.json",
  "lerna.json",
  "turbo.json",
  "deno.json",
  "deno.jsonc",
  "Cargo.toml",
  "go.mod",
  "go.work",
  "pyproject.toml",
  "composer.json",
  "mix.exs",
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  "settings.gradle",
  "settings.gradle.kts",
  "MODULE.bazel",
  "WORKSPACE",
  "WORKSPACE.bazel",
  "CMakePresets.json",
  "meson.build",
  "package-lock.json",
  "npm-shrinkwrap.json",
  "pnpm-lock.yaml",
  "yarn.lock",
  "bun.lock",
  "bun.lockb",
  "Cargo.lock",
  "uv.lock",
  "poetry.lock",
  "Pipfile.lock",
  "composer.lock",
  "mix.lock",
  "deno.lock",
}
function M.relevant(file)
  local name = vim.fs.basename(file)
  if vim.tbl_contains(M.names, name) then
    return true
  end
  for _, markers in pairs(require("rootbridge.config").get().markers) do
    if vim.tbl_contains(markers, name) then
      return true
    end
  end
  return false
end
return M
