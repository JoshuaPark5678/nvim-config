-- Cache parsed Lua modules (faster startup and plugin loads)
vim.loader.enable()

-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
