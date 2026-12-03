# nvim-config

My Neovim setup, built on [LazyVim](https://www.lazyvim.org/).

## Install

Needs Neovim 0.12+ (developed and tested on 0.12.6).

```bash
mv ~/.config/nvim ~/.config/nvim.bak   # only if one already exists
git clone git@github.com:JoshuaPark5678/nvim-config.git ~/.config/nvim
nvim                                    # plugins install on first launch
```

Plugins are pinned in `lazy-lock.json`, so a fresh clone reproduces the same
setup. Delete that file if you want the newest versions instead.

## Layout

```
init.lua                  entry point, bootstraps lazy.nvim
lua/config/options.lua    options that differ from stock LazyVim
lua/config/keymaps.lua    keymaps, :Run, :W/:Wq, arrow keys disabled
lua/config/autocmds.lua   swap-file handling, markdown diagnostics off
lua/config/projects.lua   :Projects, the full-tab list of ~/dev
lua/config/theme.lua      highlight repairs applied on top of the scheme
lua/plugins/              plugin specs
lazy-lock.json            pinned plugin commits
lazyvim.json              enabled LazyVim extras
```

## Theme

The colorscheme follows the wallpaper: `~/dev/wp/wp.sh` writes a palette to
`~/.cache/wal/colors-wal.vim` and `pywal16` reads it. `lua/config/theme.lua`
then repairs the highlights that a generated palette gets wrong (selection
contrast, dim text, fixed diagnostic colors).

Without that cache, on a fresh clone or a machine without `wp.sh`, Neovim
falls back to the built-in `habamax`. Nothing errors, it just is not
wallpaper-matched until you run `wp.sh` once. `:PywalReload` re-reads the
palette after a wallpaper change, which otherwise happens on focus.
