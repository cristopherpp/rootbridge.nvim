local M = {}

local created = {}

function M.tempdir()
  local directory = vim.fn.tempname()
  vim.fn.mkdir(directory, "p")
  -- macOS may return /var here while buffer/cwd APIs expose /private/var.
  directory = vim.fs.normalize(vim.uv.fs_realpath(directory) or directory)
  created[#created + 1] = directory
  return directory
end

function M.join(...)
  return vim.fs.joinpath(...)
end

function M.directory(path)
  vim.fn.mkdir(path, "p")
  return path
end

function M.file(path, contents)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(vim.split(contents or "", "\n", { plain = true }), path)
  return path
end

function M.raw_file(path, contents)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local fd = assert(vim.uv.fs_open(path, "w", 420))
  assert(vim.uv.fs_write(fd, contents or "", 0))
  assert(vim.uv.fs_close(fd))
  return path
end

function M.cleanup()
  for _, directory in ipairs(created) do
    vim.fn.delete(directory, "rf")
  end
  created = {}
  require("rootbridge").invalidate()
end

function M.eq(expected, actual, message)
  if not vim.deep_equal(expected, actual) then
    error(
      (message or "values differ")
        .. ("\nexpected: %s\nactual:   %s"):format(vim.inspect(expected), vim.inspect(actual)),
      2
    )
  end
end

function M.truthy(value, message)
  if not value then
    error(message or "expected a truthy value", 2)
  end
end

return M
