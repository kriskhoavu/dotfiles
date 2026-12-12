-- Make :restart start clean.
-- :restart has no pre-save hook, so a saved Neo-tree fails with E95.

local terminal_env = require("util.terminal-env")

local api = vim.api

local M = {}

local group = api.nvim_create_augroup("RestartClean", { clear = true })

local function wipe_all_buffers()
    for _, buf in ipairs(api.nvim_list_bufs()) do
        if api.nvim_buf_is_valid(buf) then
            pcall(api.nvim_buf_delete, buf, { force = true })
        end
    end
end

local function open_start_layout()
    vim.cmd("silent! only")
    terminal_env.without_tmux(function()
        vim.cmd("terminal")
    end)
    vim.cmd("stopinsert")

    pcall(vim.cmd, "Neotree show")
end

function M.restart()
    if package.loaded["neo-tree"] then
        pcall(vim.cmd, "Neotree close")
    end
    wipe_all_buffers()

    vim.cmd("restart")
end

-- Builtins cannot be shadowed, so abbreviate a bare :restart.
vim.cmd([[
  cnoreabbrev <expr> restart
    \ (getcmdtype() ==# ':' && getcmdline() ==# 'restart')
    \ ? 'lua require("features.clean-restart").restart()'
    \ : 'restart'
]])

if vim.v.startreason == "restart" then
    -- The old process still holds the swapfile. Hide that false alarm.
    local shortmess = vim.o.shortmess
    vim.opt.shortmess:append("A")

    api.nvim_create_autocmd("VimEnter", {
        group = group,
        once = true,
        callback = function()
            vim.schedule(function()
                wipe_all_buffers()
                open_start_layout()
                vim.o.shortmess = shortmess
            end)
        end,
    })
end

return M
