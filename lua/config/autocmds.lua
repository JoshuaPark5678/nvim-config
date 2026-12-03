-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- NOTE: theme hooks (transparency, :PywalReload, wallpaper watcher) live in
-- lua/config/theme.lua, wired up from lua/plugins/colorscheme.lua.

-- Swap files: never hand the E325 "ATTENTION" prompt to Neovim.
-- snacks' explorer adds files as unloaded buffers (bufadd) and then opens them
-- with `:buffer N`. A swap check inside that Lua call cannot prompt for input,
-- so instead of the O/E/R/D/Q/A menu it throws the message as an error
-- (E5108: ... Vim(buffer):E325: ATTENTION). Answering it up front keeps file
-- opening working; the swap file itself is left on disk for :recover.
vim.api.nvim_create_autocmd("SwapExists", {
  callback = function()
    vim.v.swapchoice = "e" -- edit anyway; the swap stays on disk
    vim.notify(
      ("Swap file for %s exists, opening anyway. Inspect with :recover, or delete %s"):format(
        vim.fn.fnamemodify(vim.v.swapname, ":t"),
        vim.v.swapname
      ),
      vim.log.levels.WARN
    )
  end,
})

-- Markdown buffers: no diagnostics (markdownlint etc.). Vault notes are prose,
-- and lint errors about line length / blank lines are pure noise while writing.
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "markdown", "markdown.mdx" },
  callback = function(args)
    vim.diagnostic.enable(false, { bufnr = args.buf })
  end,
})
