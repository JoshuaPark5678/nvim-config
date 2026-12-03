-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Anything LazyVim already sets is left out on purpose, so this file only
-- shows what actually differs from stock LazyVim.

vim.g.autoformat = false

-- Show the buffer bar. LazyVim hides it (showtabline = 0), which silently
-- disables buffer rearranging: ]B / [B move the current buffer right / left
-- in that bar, and with no bar there is nothing to reorder.
vim.opt.showtabline = 2

-- Indentation: 4 spaces everywhere (LazyVim ships 2).
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true

-- Visual setup: FiraCode Nerd Font, true color, global statusline
vim.g.have_nerd_font = true
vim.opt.guifont = "FiraCode Nerd Font Mono:h11" -- GUI only (neovide); ignored in kitty
vim.opt.scrolloff = 8
vim.opt.pumblend = 0 -- solid completion popup (LazyVim uses 10)
-- Append rather than assign: LazyVim's fillchars table carries the fold icons
-- and the diff fill, and a plain assignment drops all of them.
vim.opt.fillchars:append({ eob = " " })

-- netrw (:Vex): keep the explorer window from being swapped with what you open
vim.g.netrw_browse_split = 2  -- Enter opens picked file in a vertical split, not the netrw window
vim.g.netrw_altv = 1          -- that split opens on the right-hand side
vim.g.netrw_banner = 0        -- no "Netrw directory listing" header
vim.g.netrw_liststyle = 3     -- plain tree listing, no wide columns

-- Long LSP/linter messages: wrap the float instead of clipping at the window edge
vim.diagnostic.config({
  float = { wrap = true, border = "rounded" },
})
