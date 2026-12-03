-- Keymaps are automatically loaded on the VeryLazy event.
-- Default keymaps that are always set:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add additional keymaps below.

-- Shift + h/l: move between open files, following the buffer bar's order.
-- BufferLineCycle* (not :bprevious/:bnext) so that rearranging with [B / ]B is
-- respected: native buffer order is by buffer number, not the bar's order.
vim.keymap.set("n", "<S-h>", "<cmd>BufferLineCyclePrev<CR>", { desc = "Previous file" })
vim.keymap.set("n", "<S-l>", "<cmd>BufferLineCycleNext<CR>", { desc = "Next file" })
vim.keymap.set("n", "[b", "<cmd>BufferLineCyclePrev<CR>", { desc = "Previous file" })
vim.keymap.set("n", "]b", "<cmd>BufferLineCycleNext<CR>", { desc = "Next file" })

-- Ctrl+Shift + h/l: move the current buffer left/right, same as [B / ]B.
-- Terminals normally fold Ctrl+Shift+X into the same byte as Ctrl+X; when that
-- happens these never fire and <C-h>/<C-l> window movement keeps working.
vim.keymap.set("n", "<C-S-h>", "<cmd>BufferLineMovePrev<CR>", { desc = "Move buffer left" })
vim.keymap.set("n", "<C-S-l>", "<cmd>BufferLineMoveNext<CR>", { desc = "Move buffer right" })

-- Shift+J used to join the next line onto this one; it is now unbound, so a
-- stray capital J can't silently mangle a line.
vim.keymap.set("n", "J", "<Nop>", { desc = "Unbound (was join lines)" })

-- q used to start a macro recording, which is easy to hit by accident. Now
-- <leader>m starts one (into register q) and plain q stops it. Bare q with no
-- recording in progress does nothing, which also drops the q: and q/ cmdline
-- windows (use <C-f> from the cmdline if you want one).
--
-- The stop key lands at the end of the macro as a keystroke. That is harmless:
-- on replay it hits this same mapping, sees no recording, and does nothing.
-- Buffer-local q mappings are unaffected: help, :Lazy, telescope, the
-- :Projects screen and the :Run terminal still close with q and Q.
vim.keymap.set("n", "<leader>m", function()
  if vim.fn.reg_recording() == "" then
    vim.cmd("normal! qq") -- start recording into register q
  end
end, { desc = "Record macro into q" })
vim.keymap.set("n", "q", function()
  if vim.fn.reg_recording() ~= "" then
    vim.cmd("normal! q") -- stop the recording in progress
  end
end, { desc = "Stop recording (q is otherwise unbound)" })

-- Window navigation is already <C-h/j/k/l>, set by LazyVim:
--   <C-h> Go to Left Window, <C-j> Lower, <C-k> Upper, <C-l> Right

-- :Run -- run the current file in a terminal split.
-- One command per extension; %-modifiers are expanded at runtime.
local runners = {
  py = "python3 %",
  js = "node %",
  ts = "deno run %",
  rs = "cargo run",
  go = "go run %",
  c = "gcc % -o /tmp/%:t:r.out && /tmp/%:t:r.out",
  cpp = "g++ % -o /tmp/%:t:r.out && /tmp/%:t:r.out",
  java = "javac % && java %:t:r",
  rb = "ruby %",
  sh = "bash %",
  lua = "lua %",
  pl = "perl %",
  hs = "runhaskell %",
}

-- Expand vim filename modifiers (%:t:r, %:t, %) in the runner string. The
-- replacement goes through a function so a path containing "%" is inserted
-- literally instead of being read as a capture reference.
local function expand_paths(cmd)
  return (cmd
    :gsub("%%:t:r", function() return vim.fn.expand("%:t:r") end)
    :gsub("%%:t", function() return vim.fn.expand("%:t") end)
    :gsub("%%", function() return vim.fn.expand("%") end))
end

vim.api.nvim_create_user_command("Run", function()
  vim.cmd("silent! write")
  local ext = vim.fn.expand("%:e")
  local cmd = runners[ext]
  if not cmd then
    vim.notify("No runner configured for ." .. ext .. " files", vim.log.levels.WARN)
    return
  end
  cmd = expand_paths(cmd)

  -- Scratch buffer that dies with its window: without bufhidden = "wipe" every
  -- :Run leaves a dead terminal buffer behind in :ls and in pickers.
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_open_win(buf, true, { split = "below", height = 15 })

  -- jobstart with term = true is the current replacement for the deprecated
  -- termopen(); it attaches the pty to the current (unmodified) buffer, which
  -- is the scratch buffer opened just above.
  vim.fn.jobstart(cmd, {
    term = true,
    on_exit = function()
      -- q or Q closes the split (a terminal swallows <Esc> in insert mode,
      -- so the normal-mode <Esc> here only works after leaving insert).
      for _, key in ipairs({ "q", "Q", "<Esc>" }) do
        vim.api.nvim_buf_set_keymap(buf, "n", key, "<cmd>close!<CR>", { noremap = true, silent = true })
      end
    end,
  })
  -- the terminal is named term://...; rename it so :ls stays readable
  vim.api.nvim_buf_set_name(buf, "run://" .. vim.fn.expand("%:t"))
  vim.cmd("startinsert!")
end, { desc = "Run current file in horizontal terminal split" })

-- :run is the lowercase alias, but only when it is the first word on the
-- command line, so e.g. :!make run is left alone.
vim.cmd("cabbrev run <c-r>=(getcmdtype() == ':' && getcmdpos() == 1 ? 'Run' : 'run')<CR>")

vim.api.nvim_create_user_command("W", "write", { desc = "Like :w" })
vim.api.nvim_create_user_command("Wq", "write quit", { desc = "Like :wq" })

-- Arrow keys are dead in normal and insert mode; use h/j/k/l.
for _, key in ipairs({ "<Up>", "<Down>", "<Left>", "<Right>" }) do
  vim.keymap.set("n", key, "<Nop>", { desc = "Disable arrow key in normal mode" })
  vim.keymap.set("i", key, "<Nop>", { desc = "Disable arrow key in insert mode" })
end

vim.keymap.set("i", "jk", "<Esc>", { desc = "Exit insert mode with jk" })

-- Space+e: open the snacks explorer sidebar in NORMAL mode. Focusing the list
-- explicitly matters: without it the cursor stays in the empty directory
-- buffer and j/k go nowhere. (:Vex still opens plain netrw.)
vim.keymap.set("n", "<leader>e", function()
  local picker = require("snacks").explorer()
  if picker then
    picker:focus("list")
  end
end, { desc = "Explorer" })
