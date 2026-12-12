-- Run the sh code block under the cursor.

local floats = require("ui.floats")
local terminal_env = require("util.terminal-env")
local RUNNABLE = { sh = true, bash = true, shell = true }

local background_tasks = {}

local function get_code_block_at_cursor()
    local buf = vim.api.nvim_get_current_buf()
    local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

    local start_line, lang

    for i, line in ipairs(lines) do
        if not start_line then
            local fence_lang = line:match("^```(%w+)%s*$")
            if fence_lang and RUNNABLE[fence_lang:lower()] then
                start_line = i
                lang = fence_lang:lower()
            end
        else
            if line:match("^```%s*$") then
                local end_line = i
                if cursor_line >= start_line and cursor_line <= end_line then
                    local block = {}
                    for j = start_line + 1, end_line - 1 do
                        table.insert(block, lines[j])
                    end
                    return block, lang
                end
                start_line = nil
                lang = nil
            end
        end
    end

    return nil, nil
end

-- Q, not q or Esc: the program in the terminal needs those keys.
local function is_running(job_id)
    return job_id ~= nil and vim.fn.jobwait({ job_id }, 0)[1] == -1
end

local function hide_runner(win, job_id)
    if not vim.api.nvim_win_is_valid(win) then
        return
    end
    if is_running(job_id) then
        vim.notify("Process running in background…", vim.log.levels.INFO)
    end
    vim.api.nvim_win_close(win, true)
end

local function map_hide_key(buf, close_runner)
    vim.keymap.set(
        { "n", "t" },
        "Q",
        close_runner,
        { buffer = buf, silent = true, desc = "Hide runner, keep it running" }
    )
end

local function show_task_in_float(buf, label)
    local win
    local close_runner
    close_runner = function()
        local job_id
        for _, t in ipairs(background_tasks) do
            if t.buf == buf then
                job_id = t.job_id
                break
            end
        end
        hide_runner(win, job_id)
    end

    local _
    _, win = floats.open({
        buf = buf,
        width = 0.8,
        height = 0.4,
        title = "  " .. label .. "  ",
        label = "the markdown runner",
        close = true,
        on_close = function()
            close_runner()
        end,
    })
    vim.cmd.startinsert()
    map_hide_key(buf, close_runner)
end

local function pick_background_task()
    background_tasks = vim.tbl_filter(function(t)
        return vim.api.nvim_buf_is_valid(t.buf)
    end, background_tasks)

    if #background_tasks == 0 then
        vim.notify("No background tasks running", vim.log.levels.INFO)
        return
    end

    local items = {}
    for _, t in ipairs(background_tasks) do
        local running = is_running(t.job_id)
        table.insert(items, { task = t, running = running })
    end

    local labels = vim.tbl_map(function(item)
        local status = item.running and "⏳ running" or "✅ done"
        return string.format("[%s] %s", status, item.task.label)
    end, items)

    vim.ui.select(labels, { prompt = "Background tasks" }, function(_, idx)
        if not idx then
            return
        end
        local chosen = items[idx]
        if vim.api.nvim_buf_is_valid(chosen.task.buf) then
            show_task_in_float(chosen.task.buf, chosen.task.label)
        else
            vim.notify("Task buffer is no longer available", vim.log.levels.WARN)
        end
    end)
end

-- Blocks use repo-root paths, not cwd- or file-relative ones.
local function code_block_cwd(buf)
    local file = vim.api.nvim_buf_get_name(buf)
    if file == "" then
        return vim.fn.getcwd()
    end

    local dir = vim.fn.fnamemodify(file, ":p:h")

    local root = vim.fs.root(file, { ".git" })
    if root then
        return root
    end

    return dir
end

local function run_code_block()
    local source_buf = vim.api.nvim_get_current_buf()
    local cwd = code_block_cwd(source_buf)
    local block_lines, lang = get_code_block_at_cursor()

    if not block_lines or #block_lines == 0 then
        vim.notify("No executable code block (sh/bash/shell) found at cursor", vim.log.levels.WARN)
        return
    end

    local tmpfile = vim.fn.tempname() .. ".sh"
    local f = io.open(tmpfile, "w")
    if not f then
        vim.notify("Failed to create temp file", vim.log.levels.ERROR)
        return
    end
    f:write(table.concat(block_lines, "\n") .. "\n")
    f:close()

    local close_runner
    local buf, win = floats.open({
        width = 0.8,
        height = 0.4,
        title = "  Run: " .. lang .. " block  in " .. vim.fn.fnamemodify(cwd, ":t") .. "  ",
        label = "the markdown runner",
        close = true,
        on_close = function()
            if close_runner then
                close_runner()
            end
        end,
    })

    local job_id = vim.fn.jobstart({ "bash", tmpfile }, {
        term = true,
        cwd = cwd,
        env = terminal_env.job_env,
        on_exit = function(_, exit_code)
            vim.fn.delete(tmpfile)
            vim.schedule(function()
                background_tasks = vim.tbl_filter(function(t)
                    return t.buf ~= buf
                end, background_tasks)

                if vim.api.nvim_buf_is_valid(buf) then
                    local wins = vim.fn.win_findbuf(buf)
                    if #wins == 0 then
                        vim.api.nvim_buf_delete(buf, { force = true })
                        local msg = "Markdown runner finished"
                        local level = exit_code == 0 and vim.log.levels.INFO or vim.log.levels.WARN
                        if exit_code ~= 0 then
                            msg = msg .. " (exit code: " .. exit_code .. ")"
                        end
                        vim.notify(msg, level)
                    end
                end
            end)
        end,
    })

    local label = "Run: " .. lang .. " block"
    table.insert(background_tasks, { buf = buf, job_id = job_id, label = label })

    -- Keep the job alive on close.
    vim.bo[buf].bufhidden = "hide"

    vim.cmd.startinsert()

    close_runner = function()
        hide_runner(win, job_id)
    end
    map_hide_key(buf, close_runner)
end

-- Global: a task outlives its document.
vim.keymap.set("n", "<leader>ml", pick_background_task, { desc = "List background markdown runner tasks" })

vim.api.nvim_create_autocmd("FileType", {
    pattern = "markdown",
    callback = function()
        vim.keymap.set("n", "<leader>mr", run_code_block, {
            buffer = true,
            desc = "Run markdown code block under cursor",
        })
        -- Buffer-local, so it shadows mark r only in markdown.
        vim.keymap.set("n", "mr", run_code_block, {
            buffer = true,
            desc = "Run markdown code block under cursor",
        })
    end,
})
