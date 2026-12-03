-- Wallpaper-matched colorscheme via pywal16 (reads ~/.cache/wal/colors-wal.vim).
-- No wal cache means habamax, Neovim's built-in, so startup never throws.
-- All highlight repairs live in lua/config/theme.lua (see its TWEAKS block).
local has_wal = vim.fn.filereadable(vim.fn.expand("~/.cache/wal/colors-wal.vim")) == 1

return {
  {
    "uZer/pywal16.nvim",
    name = "pywal16",
    priority = 1000,
    lazy = false,
    config = function()
      if has_wal then
        vim.cmd("colorscheme pywal16")
        -- pywal16 never sets colors_name; other plugins read it for theme
        -- detection, so declare it.
        vim.g.colors_name = "pywal16"
      else
        vim.cmd("colorscheme habamax")
      end
      require("config.theme").setup()
    end,
  },
  -- LazyVim v16 reads colorscheme from here
  { "LazyVim/LazyVim", opts = { colorscheme = has_wal and "pywal16" or "habamax" } },
}
