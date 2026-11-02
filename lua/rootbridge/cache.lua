local M = {}
local entries, first, last = {}, nil, nil
local count, hits, misses, evictions = 0, 0, 0, 0

local function unlink(node)
  if node.prev then
    node.prev.next = node.next
  else
    first = node.next
  end
  if node.next then
    node.next.prev = node.prev
  else
    last = node.prev
  end
end

local function touch(node)
  node.prev, node.next = last, nil
  if last then
    last.next = node
  else
    first = node
  end
  last = node
end

local function remove(node)
  unlink(node)
  entries[node.key] = nil
  count = count - 1
end

function M.get(key)
  local node = entries[key]
  if not node then
    misses = misses + 1
    return nil, false
  end
  hits = hits + 1
  unlink(node)
  touch(node)
  return vim.deepcopy(node.value), true
end

-- subject: filesystem dependency; tree: depends on descendants too.
function M.set(key, value, subject, tree)
  local cfg = require("rootbridge.config").get().cache
  if not cfg.enabled then
    return
  end
  if entries[key] then
    remove(entries[key])
  end
  local node = { key = key, value = vim.deepcopy(value), subject = subject, tree = tree }
  entries[key] = node
  count = count + 1
  touch(node)
  while count > cfg.max_entries do
    remove(first)
    evictions = evictions + 1
  end
end

function M.invalidate(prefix)
  if not prefix then
    entries, first, last, count = {}, nil, nil, 0
    return
  end
  for key, node in pairs(entries) do
    if key:sub(1, #prefix) == prefix then
      remove(node)
    end
  end
end

function M.invalidate_path(directory, ancestors)
  local path = require("rootbridge.path")
  for key, node in pairs(entries) do
    if
      node.subject
      and (
        path.is_ancestor(node.subject, directory)
        or ((node.tree or (ancestors and key:sub(1, 7) == "marker:")) and path.is_ancestor(directory, node.subject))
      )
    then
      remove(node)
    end
  end
end

function M.stats()
  local namespaces = {}
  for key in pairs(entries) do
    local ns = key:match("^[^:]+")
    namespaces[ns] = (namespaces[ns] or 0) + 1
  end
  return {
    entries = count,
    hits = hits,
    misses = misses,
    evictions = evictions,
    max_entries = require("rootbridge.config").get().cache.max_entries,
    namespaces = namespaces,
  }
end

function M.reset()
  M.invalidate()
  hits, misses, evictions = 0, 0, 0
end
return M
