local h = require("tests.helpers")
local path = require("rootbridge.path")

test("normalizes relative paths and identifies directories", function()
  local root = h.tempdir()
  local file = h.file(h.join(root, "space dir", "file.lua"), "return true")
  h.eq(file, path.normalize(file))
  h.eq(h.join(root, "space dir"), path.directory(file))
end)

test("iterates ancestors including the starting directory", function()
  local root = h.tempdir()
  local child = h.directory(h.join(root, "a", "b"))
  local values = {}
  for directory in path.ancestors(child) do
    values[#values + 1] = directory
    if directory == root then
      break
    end
  end
  h.eq({ child, h.join(root, "a"), root }, values)
  h.truthy(path.is_ancestor(child, root))
end)

test("rejects invalid NUL-containing paths without leaking filesystem errors", function()
  h.eq(nil, path.normalize("invalid\0path"))
  local ok, err = pcall(require("rootbridge").resolve, "invalid\0path")
  h.eq(false, ok)
  h.truthy(tostring(err):match("unable to normalize"))
end)

test("uses platform-appropriate path equality", function()
  local root = h.tempdir()
  h.truthy(path.equal(root, root))
  if vim.fn.has("win32") == 1 then
    h.truthy(path.equal(root:lower(), root:upper()))
  end
end)

test("recognizes filesystem aliases without rewriting logical paths", function()
  if vim.fn.has("win32") == 1 then
    return
  end
  local root = h.tempdir()
  local real = h.directory(h.join(root, "real", "child"))
  local alias = h.join(root, "alias")
  assert(vim.uv.fs_symlink(h.join(root, "real"), alias, { dir = true }))

  h.truthy(path.equal(h.join(alias, "child"), real))
  h.truthy(path.is_ancestor(real, alias))
  h.truthy(path.is_ancestor(h.join(alias, "child"), h.join(root, "real")))
  h.eq(h.join(alias, "child"), path.normalize(h.join(alias, "child")))
end)
