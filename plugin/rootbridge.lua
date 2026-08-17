if vim.g.loaded_rootbridge == 1 then
  return
end
vim.g.loaded_rootbridge = 1

require("rootbridge")._bootstrap()
