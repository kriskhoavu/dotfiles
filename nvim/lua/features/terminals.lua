local api = vim.api
local fn = vim.fn
local floats = require("ui.floats")
local terminal_env = require("util.terminal-env")
local state = { buf = -1, win = -1 }

local function open_float()
    return floats.open({
        buf = state.buf,
        width = 0.8,
        height = 0.8,
        label = "the floating terminal",
    })
end

local function toggle_floating_terminal()
    if api.nvim_win_is_valid(state.win) then
        api.nvim_win_hide(state.win)
        return
    end

    state.buf, state.win = open_float()
    if state.paint then
        state.paint()
    end

    if vim.bo[state.buf].buftype ~= "terminal" then
        -- :terminal swaps in a new buffer, so guard that one, not the scratch.
        terminal_env.without_tmux(vim.cmd.terminal)
        state.buf = api.nvim_get_current_buf()
        vim.bo[state.buf].buflisted = false
        floats.keep_focus_inside(state.buf, "the floating terminal")
        state.paint = floats.close_button(
            function()
                return state.win
            end,
            state.buf,
            {
                on_close = function()
                    if api.nvim_win_is_valid(state.win) then
                        api.nvim_win_hide(state.win)
                        state.win = -1
                    end
                end,
            }
        )
    end

    vim.cmd.startinsert()
end

api.nvim_create_user_command("FloatingTerminal", toggle_floating_terminal, {})
vim.keymap.set({ "n", "t" }, "<leader>9", toggle_floating_terminal, { desc = "Toggle floating terminal" })

vim.keymap.set("n", "<leader>tt", function()
    local dir = require("util.neo-tree-node").dir()

    -- "enew" would take over the Neo-tree window, so move to an editor first.
    require("util.edit-windows").focus({ split = true })

    vim.cmd("enew")
    if dir then
        -- Not :lcd, which would leak into the saved session.
        fn.jobstart(vim.o.shell, { term = true, cwd = dir, env = terminal_env.job_env })
    else
        terminal_env.without_tmux(function()
            vim.cmd("terminal")
        end)
    end
    vim.cmd("startinsert")
end, { desc = "Open terminal as tab" })
