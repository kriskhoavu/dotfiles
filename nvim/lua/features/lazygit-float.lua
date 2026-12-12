-- \3: lazygit for the current repo in a float.
local float_state = { buf = -1, win = -1 }

-- Wipe the dead buffer, else the next open reuses it.
local function discard_dead_terminal()
    if vim.api.nvim_win_is_valid(float_state.win) then
        pcall(vim.api.nvim_win_hide, float_state.win)
    end
    if vim.api.nvim_buf_is_valid(float_state.buf) then
        pcall(vim.api.nvim_buf_delete, float_state.buf, { force = true })
    end
    float_state.buf, float_state.win = -1, -1
end

function _G.LazygitOpenFile(path, line)
    -- Defer, so the shim returns and lazygit's UI does not block.
    vim.schedule(function()
        if vim.api.nvim_win_is_valid(float_state.win) then
            vim.api.nvim_win_hide(float_state.win)
            float_state.win = -1
        end

        require("features.lazygit-launcher").open_file(path, line)
    end)

    return ""
end

local function toggle_lazygit()
    if vim.api.nvim_win_is_valid(float_state.win) then
        vim.api.nvim_win_hide(float_state.win)
        float_state.win = -1
        return
    end

    local floats = require("ui.floats")
    local buf, win = floats.open({
        buf = float_state.buf,
        label = "lazygit",
    })
    float_state.buf, float_state.win = buf, win

    if not float_state.paint then
        float_state.paint = floats.close_button(
            function()
                return float_state.win
            end,
            buf,
            {
                on_close = function()
                    if vim.api.nvim_win_is_valid(float_state.win) then
                        vim.api.nvim_win_hide(float_state.win)
                        float_state.win = -1
                    end
                end,
            }
        )
    end
    float_state.paint()

    if vim.bo[buf].buftype ~= "terminal" then
        require("features.lazygit-launcher").start({
            on_exit = function()
                vim.schedule(discard_dead_terminal)
            end,
        })
    end

    vim.cmd.startinsert()
end

vim.keymap.set({ "n", "t" }, "<leader>3", toggle_lazygit, { desc = "Toggle lazygit" })
