-- Startup dashboard: the custom header, plus only the actions actually used.
--
-- Dropped from the stock list on purpose: Find File, New File, Find Text,
-- Recent Files, Restore Session, Lazy Extras, Lazy. The plugin UIs are still
-- there as :Lazy and :LazyExtras when you actually need them.
--
-- Everything here opens either the snacks explorer tree (NORMAL mode, j/k
-- work) or, for `p`, the full-tab project list in lua/config/projects.lua.
local projects = require("config.projects")

return {
  "folke/snacks.nvim",
  opts = {
    dashboard = {
      preset = {
        keys = {
          { key = "e", desc = "Explorer (cwd)", action = function() projects.tree() end },
          { key = "p", desc = "Projects (~/dev)", action = projects.open },
          {
            key = "c",
            desc = "Config dir",
            action = function() projects.tree(vim.fn.stdpath("config")) end,
          },
          { key = "q", desc = "Quit", action = ":qa" },
        },
        header = [[🬦🬹🬹🬹  🬦🬹🬹🬹🬦🬹🬹🬓   🬞🬵🬹🬹🬹🬹🬹🬹🬹🬭   🬦🬹🬹🬹 🬹🬹🬹🬓 🬹🬹🬹
▐███  ▐███▐██▌  🬵██████████🬲  ▐███🬹███▌ ███
▐███  ▐███▐██▌  ███🬄    🬁███🬓 ▐███████▌ ███
▐███ 🬭🬷███▐██▌  ███🬓    🬞███🬄 ▐███🬹███▌ ███
▐███ █████▐██▌  🬊██████████🬕  ▐███████▌ ███
▐███ 🬂🬨███▐██▌   🬁🬊🬎🬎🬎🬎🬎🬎🬎🬂    🬭🬭🬭🬭🬭🬭🬭🬭🬭🬰🬰🬰
▐███  ▐███▐██▌      ▐██🬺       ████████████
▐███🬹🬹▐███▐██▌ 🬦🬹🬹🬹🬹🬻███🬹🬹🬹🬹🬓  ███🬴🬰🬰🬰🬰🬰███
▐█████▐███▐██▌ ▐████████████▌  ████████████
]],
      },
    },
  },
}
