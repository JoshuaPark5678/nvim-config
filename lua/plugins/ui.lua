-- Stock LazyVim UI, with two fixes:
--
-- 1. lualine's "auto" theme can't detect pywal (pywal never sets colors_name
--    and our Normal/StatusLine are transparent), so it generated a black
--    fallback bar. Pin it to pywal16's own shipped theme instead -- same stock
--    layout, wallpaper-matched pills, and a transparent middle that blends
--    with the editor. With no wal cache there is nothing to match, so fall
--    back to "auto", which builds a theme from the active colorscheme.
--
-- 2. Telescope opens its pickers in normal mode, so j/k move the selection
--    straight away. Press i to start typing a filter.
local has_wal = vim.fn.filereadable(vim.fn.expand("~/.cache/wal/colors-wal.vim")) == 1

return {
  {
    "nvim-lualine/lualine.nvim",
    opts = { options = { theme = has_wal and "pywal16-nvim" or "auto" } },
  },
  {
    "nvim-telescope/telescope.nvim",
    opts = function(_, opts)
      opts.defaults = vim.tbl_deep_extend("force", opts.defaults or {}, { initial_mode = "normal" })
    end,
  },
  {
    "folke/noice.nvim",
    opts = {
      -- Route popup bodies to the solid float bg. The command_palette
      -- preset maps these views to transparent Normal, letting buffer
      -- text show through the popup.
      views = {
        cmdline_popup = { win_options = { winhighlight = { Normal = "NormalFloat" } } },
        cmdline_popupmenu = { win_options = { winhighlight = { Normal = "NormalFloat" } } },
      },
    },
  },
}
