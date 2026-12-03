-- LaTeX support: extra is imported in lua/config/lazy.lua,
-- this file just overrides vimtex defaults.
return {
  {
    "lervag/vimtex",
    config = function()
      vim.g.vimtex_mappings_disable = { ["n"] = { "K" } }
      vim.g.vimtex_quickfix_method = vim.fn.executable("pplatex") == 1 and "pplatex" or "latexlog"

      -- Compiler: latexmk with continuous preview
      vim.g.vimtex_compiler_method = "latexmk"
      vim.g.vimtex_compiler_latexmk = {
        continuous = 1,
        callback = 1,
        executable = "latexmk",
        options = {
          "-verbose",
          "-file-line-error",
          "-synctex=1",
          "-interaction=nonstopmode",
        },
      }

      -- Viewer: zathura with forward/inverse search
      vim.g.vimtex_view_method = "zathura"

      -- Conceal math symbols for readability (conceallevel itself is a global
      -- LazyVim default of 2, so it is not set here)
      vim.g.tex_conceal = "abdmg"
    end,
    keys = {
      { "<localLeader>l", "", desc = "+vimtex", ft = "tex" },
    },
  },
}
