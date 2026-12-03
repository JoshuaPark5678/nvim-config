-- Markdown: plain, unrendered, unlinted.
-- The vault is mostly .md and LazyVim's markdown extra turns every note into
-- rendered headings + markdownlint diagnostics. Both are noise for editing
-- prose that is already read in Obsidian, so they are off here.
return {
  {
    "MeanderingProgrammer/render-markdown.nvim",
    -- keep the plugin installed (LazyVim extra pulls it) but never render
    opts = { enabled = false },
  },
}
