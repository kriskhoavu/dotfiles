-- \3: lazygit for the current repo in a float.
local lg_state = { buf = -1, win = -1 }

-- Wipe the dead buffer, else the next open reuses it.
local function reset_lazygit()
    if vim.api.nvim_win_is_valid(lg_state.win) then
        pcall(vim.api.nvim_win_hide, lg_state.win)
    end
    if vim.api.nvim_buf_is_valid(lg_state.buf) then
        pcall(vim.api.nvim_buf_delete, lg_state.buf, { force = true })
    end
    lg_state.buf, lg_state.win = -1, -1
end

function _G.LazygitOpenFile(path, line)
    -- Defer, so the shim returns and lazygit's UI does not block.
    vim.schedule(function()
        if vim.api.nvim_win_is_valid(lg_state.win) then
            vim.api.nvim_win_hide(lg_state.win)
            lg_state.win = -1
        end

        require("features.lazygit-cmd").edit(path, line)
    end)

    return ""
end

local function toggle_lazygit()
    if vim.api.nvim_win_is_valid(lg_state.win) then
        vim.api.nvim_win_hide(lg_state.win)
        lg_state.win = -1
        return
    end

    local floats = require("ui.floats")
    local buf, win = floats.open({
        buf = lg_state.buf,
        label = "lazygit",
    })
    lg_state.buf, lg_state.win = buf, win

    if not lg_state.paint then
        lg_state.paint = floats.close_button(
            function()
                return lg_state.win
            end,
            buf,
            {
                on_close = function()
                    if vim.api.nvim_win_is_valid(lg_state.win) then
                        vim.api.nvim_win_hide(lg_state.win)
                        lg_state.win = -1
                    end
                end,
            }
        )
    end
    lg_state.paint()

    if vim.bo[buf].buftype ~= "terminal" then
        require("features.lazygit-cmd").start({
            on_exit = function()
                vim.schedule(reset_lazygit)
            end,
        })
    end

    vim.cmd.startinsert()
end

vim.keymap.set({ "n", "t" }, "<leader>3", toggle_lazygit, { desc = "Toggle lazygit" })
