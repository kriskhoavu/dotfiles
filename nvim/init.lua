vim.loader.enable()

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

-- Order matters: terminal-keys' leader passthrough loads before features.
require("core.bigfile")
require("core.options")
require("core.highlighting")
require("core.keymaps")
require("core.terminal-keys")
require("core.clipboard")
require("core.autocmds")

require("features.window-title")
require("ui.active-window")
require("ui.floats")
require("ui.lsp-progress")

require("features.shortcut-help")
require("features.terminals")
require("features.markdown-runner")
require("features.file-history")
require("features.clean-restart")
require("features.multi-repo-lazygit")
require("features.tmux-navigation")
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

vim.cmd.colorscheme("onedark")

-- Ghostty Ctrl+Cmd+2/3/4 start nvim with NVIM_TOOL_TAB=2/3/4.
if vim.env.NVIM_TOOL_TAB then
    require("features.tool-tab").start(vim.env.NVIM_TOOL_TAB)
end
