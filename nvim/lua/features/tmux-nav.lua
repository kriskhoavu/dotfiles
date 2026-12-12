-- Ctrl-hjkl crosses nvim splits and tmux panes.
-- vim.system, not system(): no shell, and no wait on each move.

local M = {}

local PANE = vim.env.TMUX_PANE
local TMUX_FLAG = { h = "L", j = "D", k = "U", l = "R" }

function M.to_tmux(dir)
    if PANE then
        vim.system({ "tmux", "select-pane", "-t", PANE, "-" .. TMUX_FLAG[dir] })
    end
end

local function move(dir)
    local before = vim.api.nvim_get_current_win()
    pcall(vim.cmd.wincmd, dir) -- E11 in cmdwin
    if vim.api.nvim_get_current_win() == before then
        M.to_tmux(dir)
    end
end

local function navigate(dir)
    move(dir)
    vim.schedule(function()
        if vim.bo.buftype == "terminal" then
            vim.cmd("normal! G")
            vim.cmd.startinsert()
        end
    end)
end

for _, dir in ipairs({ "h", "j", "k", "l" }) do
    local key = "<C-" .. dir .. ">"
    vim.keymap.set("n", key, function()
        navigate(dir)
    end, { silent = true, desc = "Move to split or tmux pane" })
    vim.keymap.set("i", key, function()
        vim.cmd("stopinsert")
        vim.schedule(function()
            navigate(dir)
        end)
    end, { silent = true, desc = "Move to split or tmux pane" })
    vim.keymap.set("t", key, function()
        vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>"), "n", false)
        vim.schedule(function()
            navigate(dir)
        end)
    end, { silent = true, desc = "Move to split or tmux pane" })
end

vim.keymap.set("n", "<C-\\>", function()
    if PANE then
        vim.system({ "tmux", "select-pane", "-t", PANE, "-l" })
    end
end, { silent = true, desc = "Last tmux pane" })

return M
