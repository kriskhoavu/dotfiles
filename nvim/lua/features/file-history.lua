-- Browser-style back / forward across files (IntelliJ Cmd+[ / Cmd+]).

local api = vim.api
local fn = vim.fn

local M = {}

local MAX_ENTRIES = 50

local entries = {}
local index = 0

-- Skips recording our own jumps.
local navigating = false

local function is_file_buffer(buf)
    if not api.nvim_buf_is_valid(buf) then
        return false
    end
    if vim.bo[buf].buftype ~= "" then
        return false
    end

    local name = api.nvim_buf_get_name(buf)
    if name == "" then
        return false
    end
    if name:match("^%a[%w+.-]*://") then
        return false
    end

    return true
end

local function cursor_position()
    local ok, pos = pcall(api.nvim_win_get_cursor, 0)
    if not ok then
        return 1, 0
    end
    return pos[1], pos[2]
end

local function save_position()
    local entry = entries[index]
    if not entry then
        return
    end
    if entry.path ~= api.nvim_buf_get_name(0) then
        return
    end

    entry.lnum, entry.col = cursor_position()
end

local function record_visit(buf)
    local path = api.nvim_buf_get_name(buf)
    local lnum, col = cursor_position()

    local current = entries[index]
    if current and current.path == path then
        -- Else window switches add duplicates.
        current.lnum, current.col = lnum, col
        return
    end

    for i = #entries, index + 1, -1 do
        entries[i] = nil
    end

    entries[#entries + 1] = { path = path, lnum = lnum, col = col }

    if #entries > MAX_ENTRIES then
        table.remove(entries, 1)
    end

    index = #entries
end

local function can_reopen(entry)
    if fn.filereadable(entry.path) == 1 then
        return true
    end

    local buf = fn.bufnr(entry.path)
    return buf ~= -1 and api.nvim_buf_is_loaded(buf)
end

local function open_entry(entry)
    require("util.edit-windows").focus({ files_only = true })

    vim.cmd("edit " .. fn.fnameescape(entry.path))

    local last = api.nvim_buf_line_count(0)
    pcall(api.nvim_win_set_cursor, 0, { math.min(entry.lnum, last), entry.col })
end

local function step_history(step, what)
    save_position()

    local target = index + step
    while entries[target] and not can_reopen(entries[target]) do
        target = target + step
    end

    local entry = entries[target]
    if not entry then
        vim.notify("No " .. what .. " file in history", vim.log.levels.INFO)
        return
    end

    navigating = true
    local ok, err = pcall(open_entry, entry)
    navigating = false

    if not ok then
        vim.notify("Could not open " .. entry.path .. ": " .. tostring(err), vim.log.levels.WARN)
        return
    end

    index = target
end

function M.back()
    step_history(-1, "previous")
end

function M.forward()
    step_history(1, "next")
end

local group = api.nvim_create_augroup("FileHistory", { clear = true })

api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(args)
        if navigating then
            return
        end
        if not is_file_buffer(args.buf) then
            return
        end
        if args.buf ~= api.nvim_get_current_buf() then
            return
        end

        record_visit(args.buf)
    end,
})

api.nvim_create_autocmd("BufLeave", {
    group = group,
    callback = function(args)
        if navigating then
            return
        end
        if not is_file_buffer(args.buf) then
            return
        end

        save_position()
    end,
})

vim.keymap.set("n", "<leader>[", M.back, { desc = "Back to previous file" })
vim.keymap.set("n", "<leader>]", M.forward, { desc = "Forward to next file" })

return M
