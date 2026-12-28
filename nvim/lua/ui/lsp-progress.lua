-- LSP work in the statusline of the current window: a spinner and the task,
-- like the IntelliJ status bar. Covers a server that starts and its $/progress.
local M = {}

local FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local TICK_MS = 100
-- jdtls starts and ends many tasks in one tick. Shorter tasks are not shown.
local SHOW_AFTER_MS = 300
-- watch() can run before the server exists. Keep the timer for this long.
local KEEP_MS = 1000
local MAX_WIDTH = 60

local tasks = {} -- [client_id][token] = { title, percentage, started }
local timer
local frame = 1
local keep_until = 0
local shown -- the text of the last tick, nil when idle
local holds = {} -- [text] = true: shown while no server starts

local function starting_client()
    -- _uninitialized is private. If nvim drops it, the start is not shown.
    for _, client in ipairs(vim.lsp.get_clients({ _uninitialized = true })) do
        if not client.initialized then
            return client
        end
    end
end

-- The newest task that is old enough to show, and the oldest task of any age.
local function running_tasks()
    local now = vim.uv.now()
    local newest, oldest
    for id, by_token in pairs(tasks) do
        local client = vim.lsp.get_client_by_id(id)
        if not client then
            tasks[id] = nil
        else
            for _, task in pairs(by_token) do
                task.client = client.name
                if not oldest or task.started < oldest.started then
                    oldest = task
                end
                if now - task.started >= SHOW_AFTER_MS and (not newest or task.started > newest.started) then
                    newest = task
                end
            end
        end
    end
    return newest, oldest
end

local function text()
    local client = starting_client()
    if client then
        return client.name .. ": starting"
    end
    local held = next(holds)
    if held then
        return held
    end
    local newest, oldest = running_tasks()
    -- While the segment shows, a young task keeps it on screen: no blank between tasks.
    local task = newest or (shown and oldest)
    if not task then
        return nil
    end
    -- 'com.example.app.OrderService' -> 'OrderService'
    local title = task.title:gsub("%f[%w_]%l[%w_]*%.%f[%a]", "")
    if task.percentage and task.percentage > 0 then
        title = ("%s %d%%"):format(title, task.percentage)
    end
    local out = task.client .. ": " .. title
    if vim.fn.strchars(out) > MAX_WIDTH then
        out = vim.fn.strcharpart(out, 0, MAX_WIDTH - 1) .. "…"
    end
    return out
end

function M.statusline()
    if vim.api.nvim_get_current_win() ~= tonumber(vim.g.actual_curwin or -1) then
        return ""
    end
    return shown and (FRAMES[frame] .. " " .. shown) or ""
end

local function stop()
    if timer then
        timer:stop()
        timer:close()
        timer = nil
    end
    shown = nil
end

-- Runs the spinner while a server starts or works. Stops by itself.
function M.watch()
    keep_until = vim.uv.now() + KEEP_MS
    if timer then
        return
    end
    timer = vim.uv.new_timer()
    timer:start(
        TICK_MS,
        TICK_MS,
        vim.schedule_wrap(function()
            if not timer then
                return
            end
            frame = frame % #FRAMES + 1
            shown = text()
            local _, any = running_tasks()
            if not any and not starting_client() and not M.held() and vim.uv.now() > keep_until then
                stop()
            end
            vim.cmd.redrawstatus()
        end)
    )
end

-- For work before a server exists. The text shows until release(text).
function M.hold(text)
    holds[text] = true
    M.watch()
end

function M.release(text)
    holds[text] = nil
end

function M.held()
    return next(holds) ~= nil
end

local group = vim.api.nvim_create_augroup("lsp-progress-statusline", { clear = true })

vim.api.nvim_create_autocmd("LspProgress", {
    group = group,
    callback = function(ev)
        local id, params = ev.data.client_id, ev.data.params
        local value = params.value
        if type(value) ~= "table" then
            return
        end
        local by_token = tasks[id] or {}
        tasks[id] = by_token
        if value.kind == "end" then
            by_token[params.token] = nil
            return
        end
        local task = by_token[params.token] or { started = vim.uv.now() }
        by_token[params.token] = task
        task.title = value.title or task.title or value.message or "working"
        task.percentage = value.percentage or task.percentage
        M.watch()
    end,
})

-- Servers start on FileType.
vim.api.nvim_create_autocmd("FileType", { group = group, callback = M.watch })

local SEGMENT = "%( %{v:lua.require'ui.lsp-progress'.statusline()} %)"
local statusline = vim.o.statusline
if not statusline:find("ui.lsp-progress", 1, true) then
    -- Left end of the right side. Windows with their own statusline keep it.
    local at = statusline:find("%=", 1, true)
    vim.o.statusline = at and (statusline:sub(1, at + 1) .. SEGMENT .. statusline:sub(at + 2))
        or (statusline .. "%=" .. SEGMENT)
end

return M
