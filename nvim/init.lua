vim.loader.enable() -- Faster Lua module loading (Neovim 0.9.1+)

local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
    local lazyrepo = "https://github.com/folke/lazy.nvim.git"
    local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
    if vim.v.shell_error ~= 0 then
        vim.api.nvim_echo({
            { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
            { out, "WarningMsg" },
            { "\nPress any key to exit..." },
        }, true, {})
        vim.fn.getchar()
        os.exit(1)
    end
end
vim.opt.rtp:prepend(lazypath)

-- Order matters where two modules map the same key: core/terminal-mode.lua's
-- leader passthrough comes before the features that take over \3, \4 and \9.
require("core.bigfile")
require("core.options")
require("core.keymaps")
require("core.terminal-mode")
require("core.clipboard")
require("core.autocmds")

require("ui.window-chrome")
require("ui.floats")

require("features.shortcut-help")
require("features.terminal")
require("features.markdown-runner")
require("features.file-history")
require("features.restart-clean")
require("features.org-git")
require("features.tmux-nav")
require("features.lazygit-float")
require("features.gitsigns-diff")

require("lazy").setup({
    { import = "plugins" },
    { import = "themes" },
}, {
    rocks = { enabled = false },
    performance = {
        rtp = { disabled_plugins = { "gzip", "tarPlugin", "zipPlugin", "tutor", "netrwPlugin" } },
    },
})

-- Set Theme
vim.cmd.colorscheme("onedark")
