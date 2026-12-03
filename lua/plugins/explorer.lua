-- Explorer (snacks) tweaks that the plugin itself doesn't expose.
--
-- `y` in the explorer is bound to snacks' `explorer_yank`, which only reports
-- a count ("Yanked 1 files"). Replace it with the same behaviour plus the
-- actual paths, so you can see what landed in the register.
--
-- NOTE: patch through `init` + VeryLazy instead of `config`. A `config` here
-- would replace LazyVim's snacks config, which is the only place that calls
-- `Snacks.setup(opts)` -- and without it the dashboard never loads.
return {
  {
    "folke/snacks.nvim",
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "VeryLazy",
        once = true,
        callback = function()
          local actions = require("snacks.explorer.actions").actions
          local path = require("snacks.picker.util").path

          actions.explorer_yank = function(picker)
            -- visual mode: take the highlighted selection
            if vim.fn.mode():find("^[vV]") then
              picker.list:select()
            end

            local paths = {}
            for _, item in ipairs(picker:selected({ fallback = true })) do
              local file = path(item)
              if file then
                paths[#paths + 1] = file
              end
            end
            picker.list:set_selected() -- clear selection

            if #paths == 0 then
              return
            end

            local reg = vim.v.register or "+"
            vim.fn.setreg(reg, table.concat(paths, "\n"), "l")

            -- show at most a handful of lines, so a big selection stays readable
            local shown = {}
            for i, file in ipairs(paths) do
              if i > 5 then
                shown[#shown + 1] = ("… and %d more"):format(#paths - 5)
                break
              end
              shown[#shown + 1] = vim.fn.fnamemodify(file, ":~")
            end

            Snacks.notify(
              ("Yanked %d %s to `%s`:\n%s"):format(
                #paths,
                #paths == 1 and "path" or "paths",
                reg == "" and '"' or reg,
                table.concat(shown, "\n")
              ),
              { title = "Explorer" }
            )
          end
        end,
      })
    end,
  },
}
