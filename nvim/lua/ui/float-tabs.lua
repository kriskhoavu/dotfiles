-- Tells tmux when a float with tabs has the focus: the pane option @float_tabs.
-- tmux then sends Alt-1..9 here instead of changing its window (tmux/.tmux.conf).
local M = {}

local PANE = vim.env.TMUX and vim.env.TMUX_PANE
local sent, running, scheduled = false, false, false

local function command(on)
    local cmd = { "tmux", "set-option", "-p", "-t", PANE }
    return vim.list_extend(cmd, on and { "@float_tabs", "1" } or { "-u", "@float_tabs" })
end

-- One tmux call at a time, so an "on" cannot arrive after its "off".
local function sync()
    scheduled = false
    local on = vim.b.float_tabs == true
    if running or on == sent then
        return
    end
    sent, running = on, true
    vim.system(
        command(on),
        {},
        vim.schedule_wrap(function()
            running = false
            sync()
        end)
    )
end

-- Scheduled: a tab change enters its buffer before the buffer is marked.
local function schedule_sync()
    if PANE and not scheduled then
        scheduled = true
        vim.schedule(sync)
    end
end

function M.mark(buf)
    vim.b[buf].float_tabs = true
    schedule_sync()
end

if PANE then
    local group = vim.api.nvim_create_augroup("float_tabs", { clear = true })
    vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
        group = group,
        callback = schedule_sync,
        desc = "Tell tmux if a float with tabs has the focus",
    })
    vim.api.nvim_create_autocmd("VimLeavePre", {
        group = group,
        callback = function()
            if sent or running then
                vim.system(command(false)):wait(500)
            end
        end,
        desc = "Give Alt-1..9 back to tmux",
    })
end

return M
