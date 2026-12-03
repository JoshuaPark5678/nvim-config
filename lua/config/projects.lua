-- Project switcher: a centered, full-tab list of every directory in ~/dev.
-- Opened from the dashboard with `p`, or with :Projects.
--
--   Enter / o  open the project (cd + explorer tree)
--   d          delete (system trash; second confirm if git has uncommitted work)
--   r          rename
--   n          create a new project directory
--   t          terminal in the project
--   g          lazygit in the project
--   y          yank the path
--   q / <Esc>  close
local M = {}

--- State of the currently open screen (nil when closed).
local S = {
  buf = nil,
  dirs = {},
  entry_start = 1, -- 1-based buffer line of the first project
  pad = 0, -- left padding used for centering
  col = 0, -- cursor column: first visible character of an entry
  index = 1, -- highlighted project (1-based)
}

local BAR = "│"
local BAR_BYTES = #BAR -- UTF-8: the box glyph is 3 bytes, 1 cell wide

local function dev_root()
  return vim.fn.expand("~/dev")
end

--- Where the "last opened from this screen" timestamps live.
--- @return string
local function usage_file()
  return vim.fn.stdpath("state") .. "/projects.json"
end

--- @return table<string, number> project path -> unix time of its last open
local function load_usage()
  local f = io.open(usage_file(), "r")
  if not f then
    return {}
  end
  local data = f:read("*a")
  f:close()
  local ok, decoded = pcall(vim.json.decode, data)
  if not ok or type(decoded) ~= "table" then
    return {}
  end
  return decoded
end

--- @param usage table<string, number>
local function save_usage(usage)
  local f = io.open(usage_file(), "w")
  if not f then
    return
  end
  f:write(vim.json.encode(usage))
  f:close()
end

--- Every project directory under ~/dev, most recently used first.
--- Order: projects opened from this screen (newest timestamp first), then the
--- rest by the newest file edited inside them (vim.v.oldfiles is newest first),
--- then alphabetically for anything never visited.
--- @return string[]
function M.dirs()
  local root = dev_root()
  local dirs = {}
  for name in vim.fs.dir(root) do
    local path = root .. "/" .. name
    if name:sub(1, 1) ~= "." and vim.fn.isdirectory(path) == 1 then
      dirs[#dirs + 1] = path
    end
  end

  local usage = load_usage()
  local seen = {}
  for i, file in ipairs(vim.v.oldfiles) do
    if file:sub(1, #root + 1) == root .. "/" then
      local top = file:sub(#root + 2):match("^([^/]+)")
      if top then
        seen[root .. "/" .. top] = seen[root .. "/" .. top] or i
      end
    end
  end

  table.sort(dirs, function(a, b)
    local ua, ub = usage[a], usage[b]
    if ua and not ub then
      return true
    elseif ub and not ua then
      return false
    elseif ua and ub and ua ~= ub then
      return ua > ub
    end
    local sa, sb = seen[a] or math.huge, seen[b] or math.huge
    if sa ~= sb then
      return sa < sb
    end
    return a:lower() < b:lower()
  end)
  return dirs
end

--- Open the snacks explorer at `cwd` with the cursor inside the tree.
--- `Snacks.explorer()` alone leaves focus in the now-empty directory buffer,
--- so j/k would go nowhere.
--- @param cwd? string
function M.tree(cwd)
  local picker = require("snacks").explorer({ cwd = cwd })
  if picker then
    picker:focus("list")
  end
end

--- Switch the session to `dir`: change cwd, then open the explorer tree there.
--- Also records the visit so the list can sort by recency.
--- @param dir string
function M.enter(dir)
  local usage = load_usage()
  usage[dir] = os.time()
  save_usage(usage)
  vim.fn.chdir(dir)
  M.tree(dir)
end

--- @param msg string
--- @param level? integer
local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO)
end

--- Selection colour for the highlighted project row. The theme defines
--- CursorLine without any colours, so it is invisible; copy Visual's instead.
local function ensure_selected_hl()
  local visual = vim.api.nvim_get_hl(0, { name = "Visual" })
  local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
  vim.api.nvim_set_hl(0, "ProjectsSelected", {
    bg = visual.bg or normal.bg,
    fg = visual.fg or normal.fg,
    bold = true,
  })
end

local selected_ns = vim.api.nvim_create_namespace("projects.selected")

--- Highlight just the project name on the current row, not the whole line.
local function mark_selected()
  local buf = S.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, selected_ns, 0, -1)
  local index = vim.fn.line(".") - S.entry_start + 1
  local dir = S.dirs[index]
  if not dir then
    return
  end
  local name = vim.fn.fnamemodify(dir, ":t")
  vim.api.nvim_buf_add_highlight(
    buf,
    selected_ns,
    "ProjectsSelected",
    S.entry_start + index - 2, -- 0-based row
    S.col,
    S.col + #name
  )
end

--- Move the cursor by `delta` entries, never leaving the project block.
--- @param delta number
local function move(delta)
  local first = S.entry_start
  local last = S.entry_start + #S.dirs - 1
  local line = vim.fn.line(".")
  if line < first or line > last then
    -- cursor is on the title or the legend: snap to the nearest end
    line = delta > 0 and first or last
  else
    line = line + delta
  end
  line = math.max(first, math.min(last, line))
  pcall(vim.api.nvim_win_set_cursor, 0, { line, S.col })
  S.index = line - first + 1
end

--- Number of uncommitted changes, 0 when not a repo or git fails.
--- @param dir string
local function git_dirty(dir)
  if vim.fn.isdirectory(dir .. "/.git") ~= 1 then
    return 0
  end
  local out = vim.fn.system({ "git", "-C", dir, "status", "--porcelain" })
  if vim.v.shell_error ~= 0 then
    return 0
  end
  return #vim.split(out, "\n", { trimempty = true })
end

--- @return string|nil project under the cursor
local function current()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  return S.dirs[row - S.entry_start + 1]
end

--- Rebuild the buffer: a box wrapped around the menu, centered in the window.
--- The frame spans the full window height, so it reads as a screen border.
--- Entries are left-aligned inside the box so the cursor column is the same on
--- every project; the title and legend are centered.
--- @param index? number project to put the cursor on (1-based)
local function render(index)
  local buf = S.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end

  local entries = {}
  for _, dir in ipairs(S.dirs) do
    entries[#entries + 1] = vim.fn.fnamemodify(dir, ":t")
  end

  local title = vim.fn.fnamemodify(dev_root(), ":~") .. "/"
  local legend = "enter open · d delete · r rename · n new · t terminal · g git · y yank · q quit"

  -- widest content line decides the box width
  local content_w = vim.fn.strdisplaywidth(legend)
  for _, line in ipairs(entries) do
    content_w = math.max(content_w, vim.fn.strdisplaywidth(line))
  end
  content_w = math.max(content_w, vim.fn.strdisplaywidth(title))

  local win = vim.api.nvim_get_current_win()
  local vwidth = vim.api.nvim_win_get_width(win)
  local vheight = vim.api.nvim_win_get_height(win)

  -- never wider than the window: shrink the box and truncate text instead
  local inner = math.min(content_w + 4, math.max(8, vwidth - 2))
  local box_w = inner + 2 -- plus the two border cells
  local box_pad = math.max(0, math.floor((vwidth - box_w) / 2))

  --- Truncate text to `cells` display cells, ending in an ellipsis.
  --- @param text string
  --- @param cells number
  --- @return string
  local function fit(text, cells)
    if vim.fn.strdisplaywidth(text) <= cells then
      return text
    end
    local out = vim.fn.strcharpart(text, 0, math.max(0, cells - 1))
    while #out > 0 and vim.fn.strdisplaywidth(out) > cells - 1 do
      out = vim.fn.strcharpart(out, 0, math.max(0, vim.fn.strchars(out) - 1))
    end
    return out .. "…"
  end

  -- Rounded ends, no horizontal rules: corners on the first and last row,
  -- blank padding rows so the curves get their own line.
  local content = { "" }
  local title_at = #content + 1
  content[title_at] = title
  content[#content + 1] = ""
  local first_entry = #content + 1
  vim.list_extend(content, entries)
  content[#content + 1] = ""
  local legend_at = #content + 1
  content[legend_at] = legend
  content[#content + 1] = ""

  local top = math.max(1, math.floor((vheight - #content) / 2) + 1)

  --- A menu row: side glyph, text, filler, side glyph.
  --- @param text string already fitted to the available width
  --- @param left number columns of leading padding inside the sides
  --- @param i number row index within `content`
  local function row(text, left, i)
    local w = vim.fn.strdisplaywidth(text)
    local right = math.max(0, inner - left - w)
    local lbar, rbar = BAR, BAR
    if i == 1 then
      lbar, rbar = "╭", "╮"
    elseif i == #content then
      lbar, rbar = "╰", "╯"
    end
    return string.rep(" ", box_pad) .. lbar .. string.rep(" ", left) .. text .. string.rep(" ", right) .. rbar
  end

  local lines = {}
  local hl = {} -- content index -> { left = ..., text = ... } for the highlighted rows
  for _ = 1, top - 1 do
    lines[#lines + 1] = "" -- blank rows above the menu
  end
  for i, text in ipairs(content) do
    local centered = i == title_at or i == legend_at
    -- keep at least one space inside the border, even when the text has to be
    -- truncated on a narrow window
    local left = centered and math.max(1, math.floor((inner - vim.fn.strdisplaywidth(text)) / 2)) or 2
    local fitted = fit(text, math.max(1, inner - left))
    if centered then
      hl[i] = { left = left, text = fitted }
    end
    lines[#lines + 1] = row(fitted, left, i)
  end

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  local ns = vim.api.nvim_create_namespace("projects")
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  -- Highlight exactly the text, never to end-of-line: an unbounded highlight
  -- also paints the right border glyph, which then differs from the left one.
  for i, info in pairs(hl) do
    local start = box_pad + BAR_BYTES + info.left
    vim.api.nvim_buf_add_highlight(
      buf,
      ns,
      i == title_at and "Title" or "Comment",
      top + i - 2,
      start,
      start + #info.text
    )
  end

  S.pad = box_pad
  S.entry_start = top + first_entry - 1
  S.index = math.max(1, math.min(index or S.index or 1, math.max(1, #S.dirs)))

  local row_index = S.entry_start + S.index - 1
  S.col = box_pad + BAR_BYTES + 2 -- left padding inside the border
  pcall(vim.api.nvim_win_set_cursor, win, { row_index, S.col })
  mark_selected()
end

local function refresh(index)
  S.dirs = M.dirs()
  render(index)
end

--- @param dir string
local function delete_project(dir)
  local name = vim.fn.fnamemodify(dir, ":t")
  if vim.fn.confirm("Delete " .. dir .. "?", "&Yes\n&No", 2) ~= 1 then
    return
  end
  local dirty = git_dirty(dir)
  if dirty > 0 and vim.fn.confirm(("%s has %d uncommitted change(s). Delete anyway?"):format(name, dirty), "&No\n&Yes", 1) ~= 2 then
    return
  end
  -- prefer the system trash: recoverable if the answer was wrong
  local trashed = false
  if vim.fn.executable("gio") == 1 then
    vim.fn.system({ "gio", "trash", dir })
    trashed = vim.v.shell_error == 0
  end
  if not trashed then
    vim.fn.delete(dir, "rf")
  end
  notify(
    ("Deleted %s%s"):format(name, trashed and " (moved to trash)" or ""),
    trashed and vim.log.levels.WARN or vim.log.levels.ERROR
  )
  refresh()
end

--- @param dir string
local function rename_project(dir)
  local name = vim.fn.fnamemodify(dir, ":t")
  vim.ui.input({ prompt = "Rename " .. name .. " to: ", default = name }, function(input)
    if not input or input == "" or input == name then
      return
    end
    local dest = dev_root() .. "/" .. input
    if vim.uv.fs_stat(dest) then
      notify(dest .. " already exists", vim.log.levels.ERROR)
      return
    end
    local ok, err = vim.uv.fs_rename(dir, dest)
    if not ok then
      notify("Rename failed: " .. tostring(err), vim.log.levels.ERROR)
      return
    end
    refresh()
  end)
end

local function new_project()
  vim.ui.input({ prompt = "New project name: " }, function(input)
    if not input or input == "" then
      return
    end
    local dest = dev_root() .. "/" .. input
    if vim.uv.fs_stat(dest) then
      notify(dest .. " already exists", vim.log.levels.ERROR)
      return
    end
    vim.fn.mkdir(dest, "p")
    S.dirs = M.dirs()
    local index = 1
    for i, d in ipairs(S.dirs) do
      if d == dest then
        index = i
      end
    end
    render(index)
  end)
end

function M.open()
  local dirs = M.dirs()
  if #dirs == 0 then
    notify("No project directories in " .. dev_root(), vim.log.levels.WARN)
    return
  end

  vim.cmd("tabnew")
  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  S.buf, S.dirs = buf, dirs

  vim.bo[buf].buftype = "nofile"
  -- "hide" so the buffer survives the float terminal/lazygit windows; the tab
  -- close path wipes it explicitly.
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].swapfile = false
  vim.bo[buf].buflisted = false
  vim.api.nvim_buf_set_name(buf, "projects://" .. vim.fn.fnamemodify(dev_root(), ":t"))
  -- a plain centered list: no gutter, no wrapping, so the padding is the only
  -- thing on the left
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].wrap = false
  ensure_selected_hl()
  vim.wo[win].cursorline = false -- only the project name is highlighted

  local group = vim.api.nvim_create_augroup("projects.screen", { clear = true })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      render()
    end,
  })
  -- a colorscheme switch clears custom groups, so rebuild this one
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = ensure_selected_hl,
  })

  -- Keep the cursor on a project at all times: j/k/G/gg and even mouse clicks
  -- snap back into the block, so the blank padding and the title/legend are
  -- never selectable. Also remembers the row for re-rendering on resize.
  vim.api.nvim_create_autocmd("CursorMoved", {
    group = group,
    buffer = buf,
    callback = function()
      local first = S.entry_start
      local last = S.entry_start + #S.dirs - 1
      local line = vim.fn.line(".")
      local clamped = math.max(first, math.min(last, line))
      if clamped ~= line then
        vim.schedule(function()
          pcall(vim.api.nvim_win_set_cursor, 0, { clamped, S.col })
        end)
      end
      S.index = clamped - first + 1
      mark_selected()
    end,
  })

  local function close()
    vim.cmd("tabclose")
    -- the buffer is only hidden now, so wipe it explicitly on the way out
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end

  local function open_project()
    local dir = current()
    if not dir then
      return
    end
    close()
    vim.schedule(function()
      M.enter(dir)
    end)
  end

  local function with_current(fn)
    return function()
      local dir = current()
      if dir then
        fn(dir)
      end
    end
  end

  local maps = {
    { "<CR>", open_project, "Open project" },
    { "o", open_project, "Open project" },
    { "j", function() move(vim.v.count1) end, "Next project" },
    { "k", function() move(-vim.v.count1) end, "Previous project" },
    { "<Down>", function() move(vim.v.count1) end, "Next project" },
    { "<Up>", function() move(-vim.v.count1) end, "Previous project" },
    { "gg", function() move(-#S.dirs) end, "First project" },
    { "G", function() move(#S.dirs) end, "Last project" },
    { "d", with_current(delete_project), "Delete project" },
    { "r", with_current(rename_project), "Rename project" },
    { "n", new_project, "New project" },
    {
      "t",
      with_current(function(dir)
        -- terminal(cmd, opts): the first argument is the command, so opts go second.
        -- Float, so the list below keeps its window (and its cursor) intact.
        require("snacks").terminal(nil, { cwd = dir, win = { position = "float" } })
      end),
      "Terminal here",
    },
    {
      "g",
      with_current(function(dir)
        require("snacks").lazygit({ cwd = dir, win = { position = "float" } })
      end),
      "Lazygit here",
    },
    {
      "y",
      with_current(function(dir)
        vim.fn.setreg(vim.fn.has("clipboard") == 1 and "+" or '"', dir)
        notify("Yanked " .. dir)
      end),
      "Yank path",
    },
    { "q", close, "Close" },
    { "Q", close, "Close" },
    { "<Esc>", close, "Close" },
  }
  for _, map in ipairs(maps) do
    vim.keymap.set("n", map[1], map[2], { buffer = buf, desc = map[3] })
  end

  render()
  vim.schedule(function()
    render()
  end) -- second pass, once the window has its real size
end

vim.api.nvim_create_user_command("Projects", M.open, { desc = "List projects in ~/dev" })

return M
