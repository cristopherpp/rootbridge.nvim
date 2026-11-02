-- Bounded, inert manifest reads. TOML support deliberately covers literal metadata only.
local M = {}
local path = require("rootbridge.path")
local cache = require("rootbridge.cache")
local limit = 1024 * 1024

local function stamp(file)
  local stat = vim.uv.fs_stat(file)
  if not stat or stat.type ~= "file" then
    return "missing"
  end
  return table.concat({ stat.size, stat.mtime.sec, stat.mtime.nsec, stat.ctime.sec, stat.ctime.nsec }, ":")
end

local function read(file, format, parse)
  local key = "manifest:" .. format .. ":" .. file
  local version = stamp(file)
  local entry, hit = cache.get(key)
  if hit and entry.stamp == version then
    return entry.value, entry.error
  end
  local contents, err = path.read(file, limit)
  local value
  if contents then
    value, err = parse(contents)
  end
  cache.set(key, { stamp = version, value = value, error = err }, file)
  return value, err
end

function M.text(file)
  return read(file, "text", function(data)
    return data
  end)
end

function M.json(file)
  return read(file, "json", function(data)
    local ok, value = pcall(vim.json.decode, data)
    if not ok or type(value) ~= "table" or not data:match("^%s*{") then
      return nil, "invalid JSON object"
    end
    return value
  end)
end

-- Strip comments only outside strings; complex literals remain unknown.
function M.uncomment(line, token)
  local quote, escape
  for i = 1, #line do
    local char = line:sub(i, i)
    if escape then
      escape = false
    elseif quote == '"' and char == "\\" then
      escape = true
    elseif quote then
      if char == quote then
        quote = nil
      end
    elseif char == '"' or char == "'" then
      quote = char
    elseif line:sub(i, i + #token - 1) == token then
      return line:sub(1, i - 1)
    end
  end
  return line
end

function M.string(value)
  value = vim.trim(value)
  if value:match("^'[^']*'$") then
    return value:sub(2, -2)
  end
  if value:sub(1, 1) == '"' then
    local ok, decoded = pcall(vim.json.decode, value)
    if ok and type(decoded) == "string" then
      return decoded
    end
  end
end

local function array(value)
  if not value:match("^%[.*%]$") then
    return nil
  end
  local body, result = value:sub(2, -2), {}
  while vim.trim(body) ~= "" do
    body = vim.trim(body)
    local quote = body:sub(1, 1)
    if quote ~= '"' and quote ~= "'" then
      return nil
    end
    local finish, escaped
    for i = 2, #body do
      local char = body:sub(i, i)
      if escaped then
        escaped = false
      elseif quote == '"' and char == "\\" then
        escaped = true
      elseif char == quote then
        finish = i
        break
      end
    end
    if not finish then
      return nil
    end
    local item = M.string(body:sub(1, finish))
    if not item then
      return nil
    end
    result[#result + 1] = item
    body = vim.trim(body:sub(finish + 1))
    if body ~= "" then
      if body:sub(1, 1) ~= "," then
        return nil
      end
      body = body:sub(2)
    end
  end
  return result
end

function M.toml(file)
  return read(file, "toml", function(contents)
    local result, section, pending, key = { [""] = {} }, "", nil, nil
    local multiline
    for line in (contents .. "\n"):gmatch("([^\n]*)\n") do
      line = vim.trim(M.uncomment(line, "#"))
      if multiline then
        if line:find(multiline, 1, true) then
          multiline = nil
        end
      elseif pending then
        pending = pending .. " " .. line
        if line:find("]", 1, true) then
          result[section][key] = array(pending) or false
          pending, key = nil, nil
        end
      else
        local header = line:match("^%[([%w_.-]+)%]$")
        if header then
          section = header
          result[section] = result[section] or {}
        elseif line:sub(1, 1) == "[" then
          section = ""
        elseif section then
          local name, value = line:match("^([%w_-]+)%s*=%s*(.-)%s*$")
          if name then
            local triple = value:sub(1, 3)
            if triple == string.rep('"', 3) or triple == string.rep("'", 3) then
              result[section][name] = false
              if not value:sub(4):find(triple, 1, true) then
                multiline = triple
              end
            elseif value:sub(1, 1) == "[" and not value:find("]", 1, true) then
              pending, key = value, name
            else
              result[section][name] = M.string(value) or array(value) or false
            end
          end
        end
      end
    end
    if pending then
      result[section][key] = false
    end
    result[""] = nil
    return result
  end)
end
return M
