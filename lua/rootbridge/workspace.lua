local M = {}
local path = require("rootbridge.path")
local metadata = require("rootbridge.metadata")
local cache = require("rootbridge.cache")

local function warning(info, message)
  if not vim.tbl_contains(info.diagnostics, message) then
    info.diagnostics[#info.diagnostics + 1] = message
  end
  info.complete = false
end

local function strings(value, info)
  if type(value) ~= "table" or not vim.islist(value) then
    warning(info, "unsupported or missing workspace member list")
    return {}
  end
  for _, item in ipairs(value) do
    if type(item) ~= "string" then
      warning(info, "non-string workspace member")
      return {}
    end
  end
  return value
end

local function declarations(root, info)
  local pnpm = path.join(root, "pnpm-workspace.yaml")
  local contents = metadata.text(pnpm)
  if contents then
    info.ecosystem, info.manifest, info.include_root = "javascript", pnpm, true
    local patterns, active, found = {}, false, false
    for line in (contents .. "\n"):gmatch("([^\n]*)\n") do
      line = metadata.uncomment(line, "#")
      if line:match("^packages:%s*$") then
        active, found = true, true
      elseif line:match("^packages:") then
        warning(info, "only block packages lists are supported in pnpm YAML")
      elseif active and line:match("^%S") then
        active = false
      elseif active and vim.trim(line) ~= "" then
        local value = line:match("^%s+%-%s+(.+)%s*$")
        if value then
          value = vim.trim(value)
          local quoted = metadata.string(value)
          if quoted then
            patterns[#patterns + 1] = quoted
          elseif value:match("^[%w_./*?!-]+$") then
            patterns[#patterns + 1] = value
          else
            warning(info, "unsupported pnpm member syntax")
          end
        else
          warning(info, "unsupported pnpm member syntax")
        end
      end
    end
    if not found then
      warning(info, "no supported pnpm packages declaration")
    end
    return patterns, {}, "package.json"
  end
  local npm = path.join(root, "package.json")
  local json = metadata.json(npm)
  if json and type(json.workspaces) == "table" then
    info.ecosystem, info.manifest = "javascript", npm
    return strings(json.workspaces.packages or json.workspaces, info), {}, "package.json"
  end
  local cargo = path.join(root, "Cargo.toml")
  local toml = metadata.toml(cargo)
  if toml and toml.workspace then
    info.ecosystem, info.manifest = "rust", cargo
    local patterns = strings(toml.workspace.members == nil and {} or toml.workspace.members, info)
    if toml.package then
      table.insert(patterns, 1, ".")
    end
    return patterns, strings(toml.workspace.exclude == nil and {} or toml.workspace.exclude, info), "Cargo.toml"
  end
  local go = path.join(root, "go.work")
  contents = metadata.text(go)
  if contents then
    info.ecosystem, info.manifest = "go", go
    local patterns, block = {}, false
    for line in (contents .. "\n"):gmatch("([^\n]*)\n") do
      line = vim.trim(metadata.uncomment(line, "//"))
      local value
      if line == "use (" or line == "use(" then
        block = true
      elseif block and line == ")" then
        block = false
      elseif block and line ~= "" then
        value = line
      else
        value = line:match("^use%s+(.+)$")
      end
      if value then
        local quoted = metadata.string(value)
        if quoted then
          patterns[#patterns + 1] = quoted
        elseif value:match("^[%w_./-]+$") then
          patterns[#patterns + 1] = value
        else
          warning(info, "unsupported Go use directive")
        end
      end
    end
    if block then
      warning(info, "unterminated Go use block")
    end
    return patterns, {}, "go.mod"
  end
  warning(info, "workspace membership is unavailable for this manifest")
  return {}, {}, nil
end

local ignored = { [".git"] = true, node_modules = true, target = true, vendor = true, [".venv"] = true }

local function segments(pattern, info)
  if pattern == "." then
    return {}
  end
  pattern = pattern:gsub("^%./", ""):gsub("/$", "")
  if pattern == "" or pattern:find("[\\:%z%[%]{}]") or pattern:sub(1, 1) == "/" then
    warning(info, "unsupported or external member pattern: " .. pattern)
    return nil
  end
  local parts = vim.split(pattern, "/", { plain = true })
  if #parts > require("rootbridge.config").get().workspace.max_depth then
    info.truncated = true
    warning(info, "member pattern exceeds depth limit: " .. pattern)
    return nil
  end
  for _, part in ipairs(parts) do
    if part == ".." or part == "." or part == "" then
      warning(info, "external or invalid member pattern: " .. pattern)
      return nil
    end
  end
  return parts
end

local function match_segment(name, pattern)
  local escaped = pattern:gsub("([%^%$%(%)%%%.%[%]%+%-])", "%%%1"):gsub("%*", ".*"):gsub("%?", ".")
  return name:match("^" .. escaped .. "$") ~= nil
end

local function matches(parts, names, i, j, memo)
  i, j, memo = i or 1, j or 1, memo or {}
  local key = i .. ":" .. j
  if memo[key] ~= nil then
    return memo[key]
  end
  if not parts[i] then
    return not names[j]
  end
  if parts[i] == "**" then
    local value = matches(parts, names, i + 1, j, memo) or (names[j] ~= nil and matches(parts, names, i, j + 1, memo))
    memo[key] = value
    return value
  end
  return names[j] ~= nil and match_segment(names[j], parts[i]) and matches(parts, names, i + 1, j + 1, memo)
end

function M.for_context(context)
  local root = context.roots.workspace
  local info =
    { root = root, packages = {}, diagnostics = {}, supported = false, complete = true, truncated = false, visited = 0 }
  if not root then
    warning(info, "no workspace root")
    return info
  end
  local key = "workspace:" .. root
  local saved, hit = cache.get(key)
  if hit then
    saved.cached = true
    return saved
  end
  local patterns, excludes, manifest = declarations(root, info)
  info.patterns, info.supported = vim.deepcopy(patterns), manifest ~= nil
  local include, exclude = {}, {}
  for _, pattern in ipairs(patterns) do
    local negative = info.ecosystem == "javascript" and pattern:sub(1, 1) == "!"
    local parts = segments(negative and pattern:sub(2) or pattern, info)
    if info.ecosystem == "go" and pattern:find("[*?]") then
      warning(info, "Go use paths must be literal: " .. pattern)
      parts = nil
    end
    if parts then
      table.insert(negative and exclude or include, parts)
    end
  end
  for _, pattern in ipairs(excludes) do
    local parts = segments(pattern, info)
    if parts then
      exclude[#exclude + 1] = parts
    end
  end
  local cfg = require("rootbridge.config").get().workspace
  local seen, walks = {}, {}
  local function limit()
    info.truncated = true
    warning(info, "workspace discovery limit reached; results are partial")
  end
  local function add(directory, force)
    if seen[directory] or not manifest then
      return
    end
    seen[directory] = true
    local relative = directory == root and "" or directory:sub(#root + 2)
    local names = relative == "" and {} or vim.split(relative, "/", { plain = true })
    for _, parts in ipairs(exclude) do
      if not force and matches(parts, names) then
        return
      end
    end
    local file = path.join(directory, manifest)
    local data, name
    if manifest == "package.json" then
      data = metadata.json(file)
      name = data and data.name
    elseif manifest == "Cargo.toml" then
      data = metadata.toml(file)
      name = data and data.package and data.package.name
      if not data or not data.package then
        return
      end
    else
      data = metadata.text(file)
      name = data and data:match("^%s*module%s+([^%s]+)")
    end
    if not data then
      return
    end
    if #info.packages >= cfg.max_packages then
      limit()
      return
    end
    info.packages[#info.packages + 1] = {
      root = directory,
      name = type(name) == "string" and name or nil,
      ecosystem = info.ecosystem,
      manifest = file,
      evidence = { file = info.manifest, reason = "declared workspace member" },
    }
  end
  local function children(directory)
    local result = {}
    local handle = vim.uv.fs_opendir(directory, nil, 64)
    if not handle then
      warning(info, "unable to read " .. directory)
      return result
    end
    while not info.truncated do
      local batch = vim.uv.fs_readdir(handle)
      if not batch then
        break
      end
      for _, entry in ipairs(batch) do
        info.visited = info.visited + 1
        if info.visited > cfg.max_entries then
          limit()
          break
        end
        if entry.type == "directory" and not ignored[entry.name] then
          result[#result + 1] = entry.name
        end
      end
    end
    vim.uv.fs_closedir(handle)
    table.sort(result)
    return result
  end
  local function walk(directory, parts, index, depth, pattern_id)
    if info.truncated then
      return
    end
    if depth > cfg.max_depth then
      limit()
      return
    end
    local walk_key = directory .. ":" .. pattern_id .. ":" .. index
    if walks[walk_key] then
      return
    end
    walks[walk_key] = true
    info.visited = info.visited + 1
    if info.visited > cfg.max_entries then
      limit()
      return
    end
    local part = parts[index]
    if not part then
      add(directory)
      return
    end
    if part == "**" then
      walk(directory, parts, index + 1, depth, pattern_id)
    end
    if part:find("[*?]") then
      for _, name in ipairs(children(directory)) do
        if part == "**" or match_segment(name, part) then
          walk(path.join(directory, name), parts, part == "**" and index or index + 1, depth + 1, pattern_id)
        end
      end
    elseif not ignored[part] then
      local child = path.join(directory, part)
      local stat = vim.uv.fs_lstat(child)
      if stat and stat.type == "directory" then
        walk(child, parts, index + 1, depth + 1, pattern_id)
      end
    end
  end
  if info.include_root then
    add(root, true)
  end
  for id, parts in ipairs(include) do
    walk(root, parts, 1, 0, id)
  end
  table.sort(info.packages, function(a, b)
    return a.root < b.root
  end)
  info.cached = false
  cache.set(key, info, root, true)
  return info
end

function M.related(context)
  local info = M.for_context(context)
  local result = {
    root = context.roots.package,
    workspace = info.root,
    dependencies = {},
    dependents = {},
    supported = info.ecosystem == "javascript",
    complete = info.complete,
    diagnostics = vim.deepcopy(info.diagnostics),
  }
  if not result.supported then
    return result
  end
  local names, roots = {}, {}
  for _, pkg in ipairs(info.packages) do
    roots[pkg.root] = pkg
    if pkg.name then
      names[pkg.name] = names[pkg.name] == nil and pkg or false
    end
  end
  for _, pkg in ipairs(info.packages) do
    local json = metadata.json(pkg.manifest)
    for _, field in ipairs({ "dependencies", "devDependencies", "optionalDependencies", "peerDependencies" }) do
      for name, version in pairs(json and type(json[field]) == "table" and json[field] or {}) do
        if type(version) == "string" then
          local target
          if version == "workspace:*" or version == "workspace:^" or version == "workspace:~" then
            target = names[name]
          else
            local relative = version:match("^file:(.+)$")
              or version:match("^link:(.+)$")
              or version:match("^workspace:(%..+)$")
            if relative then
              target = roots[path.normalize(path.join(pkg.root, relative))]
            end
          end
          if target then
            local edge = {
              from = pkg.root,
              to = target.root,
              name = name,
              field = field,
              evidence = { file = pkg.manifest, value = version },
            }
            if pkg.root == result.root then
              result.dependencies[#result.dependencies + 1] = edge
            end
            if target.root == result.root then
              result.dependents[#result.dependents + 1] = edge
            end
          end
        end
      end
    end
  end
  local function less(a, b)
    return a.from .. a.to .. a.field .. a.name < b.from .. b.to .. b.field .. b.name
  end
  table.sort(result.dependencies, less)
  table.sort(result.dependents, less)
  return result
end
return M
