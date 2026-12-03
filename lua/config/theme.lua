-- Theme module: every color repair in one place.
-- Plugin specs live in lua/plugins/colorscheme.lua and call M.setup().
-- UI plugin pins (lualine theme, noice views) live in lua/plugins/ui.lua.
--
-- Everything below reads pywal's globals (vim.g.color0..15, foreground,
-- background) with fallbacks, so it stays safe under the habamax fallback used
-- when there is no wallpaper cache.
--
-- TWEAKS -- the only numbers you should need to touch:
--   SEL_KEEP     selection/search block weight (1 = solid theme color,
--                0 = invisible). Terminals can't do real translucency, so we
--                fake it by pre-dimming the block toward the background.
--                This is the starting weight: apply() raises it per group
--                until the block and its text reach AA contrast, so text on
--                a highlight stays readable on pale wallpapers too.
--   TOTALS_KEEP  explorer "5/5" counter brightness (1 = full fg, 0 = invisible).
--   FIXED_ERROR / FIXED_WARN: diagnostics stay these colors on any wallpaper.
--   vivid(...) offsets in apply_syntax_accents: hue shift per code role.
--     e.g. vivid(c1, 55) = take wal accent 1, shift hue +55deg (to magenta),
--     force saturation >= 0.6, clamp lightness for dark-bg readability.
local SEL_KEEP = 0.5
local TOTALS_KEEP = 0.75
local FIXED_ERROR = "#e06c75"
local FIXED_WARN = "#e5c07b"

local M = {}

local function hex_to_rgb(hex)
  hex = hex:gsub("#", "")
  return { tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16) }
end
local function editor_bg_hex()
  if type(vim.g.background) == "string" and vim.g.background:match("^#%x%x%x%x%x%x$") then
    return vim.g.background
  end
  local ok, n = pcall(vim.api.nvim_get_hl, 0, { name = "Normal" })
  if ok and n and n.bg then
    return string.format("#%06x", n.bg)
  end
  return "#000000"
end
local function rgb_to_hsl(r, g, b)
  r, g, b = r / 255, g / 255, b / 255
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local h, s, l = 0, 0, (mx + mn) / 2
  if mx ~= mn then
    local d = mx - mn
    s = l > 0.5 and d / (2 - mx - mn) or d / (mx + mn)
    if mx == r then
      h = ((g - b) / d) % 6
    elseif mx == g then
      h = (b - r) / d + 2
    else
      h = (r - g) / d + 4
    end
    h = h * 60
  end
  return h, s, l
end
local function hsl_to_hex(h, s, l)
  h = ((h % 360) + 360) % 360
  local c = (1 - math.abs(2 * l - 1)) * s
  local x = c * (1 - math.abs((h / 60) % 2 - 1))
  local m = l - c / 2
  local r, g, b = 0, 0, 0
  if h < 60 then
    r, g, b = c, x, 0
  elseif h < 120 then
    r, g, b = x, c, 0
  elseif h < 180 then
    r, g, b = 0, c, x
  elseif h < 240 then
    r, g, b = 0, x, c
  elseif h < 300 then
    r, g, b = x, 0, c
  else
    r, g, b = c, 0, x
  end
  return string.format(
    "#%02x%02x%02x",
    math.floor((r + m) * 255 + 0.5),
    math.floor((g + m) * 255 + 0.5),
    math.floor((b + m) * 255 + 0.5)
  )
end
-- Push a wal accent into a distinct vivid band: shift hue, floor saturation,
-- clamp lightness for dark-bg readability. Keeps the wallpaper's flavor but
-- makes code roles distinguishable.
local function vivid(hex, hue_offset, min_sat)
  local c = hex_to_rgb(hex)
  local h, s, l = rgb_to_hsl(c[1], c[2], c[3])
  h = h + (hue_offset or 0)
  s = math.max(s, min_sat or 0.6)
  if s > 0.9 then
    s = 0.9
  end
  if l < 0.58 then
    l = 0.58
  elseif l > 0.72 then
    l = 0.72
  end
  return hsl_to_hex(h, s, l)
end
local function mix_strings(a_hex, b_hex, a_weight)
  local a, b = hex_to_rgb(a_hex), hex_to_rgb(b_hex)
  local m = {}
  for i = 1, 3 do
    m[i] = math.floor(a[i] * a_weight + b[i] * (1 - a_weight) + 0.5)
  end
  return string.format("#%02x%02x%02x", m[1], m[2], m[3])
end

-- WCAG relative luminance and contrast ratio, so a highlight block can pick
-- text that actually reads on it instead of inheriting the body colour.
local function rel_luma(hex)
  local c = hex_to_rgb(hex)
  local function lin(v)
    v = v / 255
    if v <= 0.03928 then
      return v / 12.92
    end
    return ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3])
end
local function contrast_ratio(a_hex, b_hex)
  local la, lb = rel_luma(a_hex), rel_luma(b_hex)
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end
-- Whichever candidate has more contrast against bg.
local function readable_on(bg_hex, dark_hex, light_hex)
  if contrast_ratio(bg_hex, dark_hex) >= contrast_ratio(bg_hex, light_hex) then
    return dark_hex
  end
  return light_hex
end
-- Build a highlight block from the theme colour: mix it toward the editor
-- background by `keep`, then pick text for it. If that pair still reads badly
-- (the dimmed block is a mid tone on many wallpapers), walk the weight back up
-- toward the untouched theme colour until the text reaches AA contrast, so the
-- block fades rather than the text.
local function readable_block(raw_hex, base_hex, fg_hex, keep)
  local bg = mix_strings(raw_hex, base_hex, keep)
  local fg = readable_on(bg, base_hex, fg_hex)
  for _ = 1, 8 do
    if contrast_ratio(bg, fg) >= 4.5 then
      break
    end
    keep = math.min(1, keep + 0.06)
    bg = mix_strings(raw_hex, base_hex, keep)
    fg = readable_on(bg, base_hex, fg_hex)
  end
  return bg, fg
end

-- Nvim-only syntax accents: pywal palettes are often near-monochrome, so
-- spread the roles across hue bands. UI chrome keeps raw pywal colors; only
-- code groups below are overridden. Skipped when pywal isn't active
-- (the fallback keeps its own syntax colors).
local function apply_syntax_accents()
  if type(vim.g.color1) ~= "string" then
    return
  end
  local c1, c2, c3, c4, c5, c6 = vim.g.color1, vim.g.color2, vim.g.color3, vim.g.color4, vim.g.color5, vim.g.color6
  local keyword = vivid(c1, 55) -- magenta
  local str = vivid(c2, -95) -- green
  local func = vivid(c4, -60) -- blue
  local type_c = vivid(c5, -140) -- cyan
  local number = vivid(c6, 30) -- orange
  local const = vivid(c5, 10) -- pink (keeps wallpaper flavor)
  local fg = vim.g.foreground or "#ffffff"
  local base = editor_bg_hex()
  local comment_gray = mix_strings(fg, base, 0.7)
  local role_groups = {
    { groups = { "Statement", "Keyword", "Conditional", "Repeat", "Label", "Exception", "@keyword", "@keyword.function", "@keyword.return", "@keyword.conditional", "@keyword.repeat", "@keyword.exception" }, val = { fg = keyword } },
    { groups = { "String", "Character", "@string", "@character" }, val = { fg = str } },
    { groups = { "Function", "@function", "@function.call", "@method", "@method.call", "@constructor" }, val = { fg = func } },
    { groups = { "Type", "@type", "@type.builtin", "Include", "PreProc", "Define", "@keyword.import" }, val = { fg = type_c } },
    { groups = { "Number", "Float", "Boolean", "@number", "@number.float", "@boolean" }, val = { fg = number } },
    { groups = { "Constant", "@constant", "@constant.builtin" }, val = { fg = const } },
    { groups = { "Comment", "@comment" }, val = { fg = comment_gray, italic = true } },
    { groups = { "Identifier", "@variable", "@parameter" }, val = { fg = fg } },
  }
  for _, role in ipairs(role_groups) do
    for _, g in ipairs(role.groups) do
      pcall(vim.api.nvim_set_hl, 0, g, role.val)
    end
  end
end

-- Fixed diagnostic colors: errors are always red, warnings always amber, no
-- matter the wallpaper. (Info/hints keep following pywal.)
local function apply_fixed_diagnostics()
  local roles = {
    { groups = { "ErrorMsg", "DiagnosticError", "DiagnosticSignError", "DiagnosticFloatingError", "@comment.error" }, val = { fg = FIXED_ERROR } },
    { groups = { "DiagnosticVirtualTextError" }, val = { fg = FIXED_ERROR, bg = "none" } },
    { groups = { "DiagnosticUnderlineError" }, val = { sp = FIXED_ERROR, undercurl = true } },
    { groups = { "WarningMsg", "DiagnosticWarn", "DiagnosticSignWarn", "DiagnosticFloatingWarn", "@comment.warning" }, val = { fg = FIXED_WARN } },
    { groups = { "DiagnosticVirtualTextWarn" }, val = { fg = FIXED_WARN, bg = "none" } },
    { groups = { "DiagnosticUnderlineWarn" }, val = { sp = FIXED_WARN, undercurl = true } },
  }
  for _, role in ipairs(roles) do
    for _, g in ipairs(role.groups) do
      pcall(vim.api.nvim_set_hl, 0, g, role.val)
    end
  end
end

-- Run every repair once. Reads `base` BEFORE clearing Normal below.
function M.apply()
  local base = editor_bg_hex()
  -- Transparent editor (kitty opacity shows through), but floats stay
  -- opaque: transparent popups let buffer text show through and turn
  -- unreadable.
  --
  -- Clear the background only, keeping every other attribute: nvim_set_hl
  -- replaces a group wholesale, so a bare { bg = "none" } would also drop the
  -- fg. Plugin code reads it back (Snacks.util.color("Normal", "fg")) and
  -- returned nil, which broke snacks.gh and the snacks healthcheck.
  for _, g in ipairs({ "Normal", "NormalNC", "SignColumn", "EndOfBuffer" }) do
    local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = g })
    hl = (ok and hl) or {}
    hl.bg = "none"
    vim.api.nvim_set_hl(0, g, hl)
  end
  for _, g in ipairs({ "NormalFloat", "Pmenu" }) do
    local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = g })
    if ok and hl then
      hl.bg = base
      vim.api.nvim_set_hl(0, g, hl)
    end
  end
  -- noice's cmdline popup maps its window to its own (undefined) group,
  -- which falls back to transparent Normal -- chain it to the solid float.
  pcall(vim.api.nvim_set_hl, 0, "NoiceCmdlinePopup", { link = "NormalFloat" })
  -- snacks' explorer counter ("5/5") links to NonText, which pywal renders
  -- near-black -- give it a readable gray instead. Defined here so snacks'
  -- own default (set with default=true) won't override it.
  pcall(vim.api.nvim_set_hl, 0, "SnacksPickerTotals", {
    fg = mix_strings(vim.g.foreground or "#ffffff", base, TOTALS_KEEP),
  })
  -- Lift dim text (git ?, line numbers, nontext): pywal bright-black is
  -- near-invisible on transparent dark bg, so pull it toward foreground.
  local dim_lift = mix_strings(vim.g.foreground or "#ffffff", base, 0.65)
  for _, g in ipairs({ "NonText", "LineNr", "LineNrAbove", "LineNrBelow", "SnacksPickerGitStatus", "SnacksPickerUnselected" }) do
    pcall(vim.api.nvim_set_hl, 0, g, { fg = dim_lift })
  end
  -- Dimmed block selection: same shape and hue as the theme color, mixed
  -- toward the background so it looks translucent. Search matches get the
  -- same treatment so everything stays consistent. The text inside the block
  -- is chosen for contrast (dark on pale blocks, the body foreground on dark
  -- ones) and the block stops fading once that pair reads well, because a
  -- half-dimmed block is a mid tone that swallows body-coloured text.
  local fg_hex = vim.g.foreground or "#ffffff"
  for _, g in ipairs({ "Visual", "VisualNOS", "Search", "IncSearch", "CurSearch" }) do
    local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = g })
    if ok and hl and hl.bg then
      hl.bg, hl.fg = readable_block(string.format("#%06x", hl.bg), base, fg_hex, SEL_KEEP)
      vim.api.nvim_set_hl(0, g, hl)
    end
  end
  apply_syntax_accents()
  apply_fixed_diagnostics()
  -- Bust lualine's cached pywal theme so its own ColorScheme handler
  -- (registered later, at VeryLazy) rebuilds it from the fresh wal cache.
  package.loaded["lualine.themes.pywal16-nvim"] = nil
end

-- Hook everything up. Called once from lua/plugins/colorscheme.lua after the
-- colorscheme loads.
function M.setup()
  -- Re-apply after every later colorscheme switch (LazyVim setup reloads the
  -- scheme after plugin configs; :PywalReload triggers one too).
  vim.api.nvim_create_autocmd("ColorScheme", {
    pattern = "*",
    callback = M.apply,
  })
  -- Manual refresh after wp.sh changes the wallpaper: :PywalReload
  vim.api.nvim_create_user_command("PywalReload", function()
    -- pywal writes colors-wal.vim, and that is what pywal16 sources. pcall
    -- keeps the command a no-op when the cache is missing.
    pcall(vim.cmd, "colorscheme pywal16")
  end, { desc = "Reload pywal16 colors from ~/.cache/wal" })
  -- Auto-reload when returning to nvim. colors.json is only the change
  -- detector (its mtime); the colors themselves live in colors-wal.vim.
  local wal_cache = vim.fn.expand("~/.cache/wal/colors.json")
  local last_mtime = vim.fn.getftime(wal_cache)
  vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
    callback = function()
      local mtime = vim.fn.getftime(wal_cache)
      if mtime > 0 and mtime ~= last_mtime then
        last_mtime = mtime
        pcall(vim.cmd, "colorscheme pywal16")
      end
    end,
  })
  M.apply()
end

return M
