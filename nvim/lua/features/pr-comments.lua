-- The comments of a Bitbucket pull request, in the review that `lgtm <number>`
-- opens (zsh/lgtm.zsh, which also makes the API call). Read only.
--   ]r / [r  next / previous comment, across files
--   \rl      list every comment    \rt  hide or show them in the diff
local M = {}

local NS = vim.api.nvim_create_namespace("pr_comments")
local PAGE = 500

-- A thread: { place = "line"|"file"|"outdated"|"general", path, side = "a"|"b",
-- line, resolved, task, notes = { { depth, author, age, text } } }
local threads = {}
local visible = true

local function notify(msg, level)
    vim.notify("PR " .. vim.env.LGTM_PR .. ": " .. msg, level or vim.log.levels.INFO)
end

local function age(ms)
    local s = os.time() - ms / 1000
    for _, unit in ipairs({ { 31536000, "y" }, { 2592000, "mo" }, { 604800, "w" }, { 86400, "d" }, { 3600, "h" } }) do
        if s >= unit[1] then
            return math.floor(s / unit[1]) .. unit[2]
        end
    end
    return math.max(0, math.floor(s / 60)) .. "m"
end

local function collect_notes(comment, depth, notes)
    notes[#notes + 1] = {
        depth = depth,
        author = comment.author.displayName or comment.author.name,
        age = age(comment.createdDate),
        text = comment.text:gsub("\r", ""),
    }
    for _, reply in ipairs(comment.comments or {}) do
        collect_notes(reply, depth + 1, notes)
    end
    return notes
end

local function to_thread(activity)
    local comment, anchor = activity.comment, activity.commentAnchor
    local thread = {
        place = "general",
        resolved = comment.threadResolved or comment.state == "RESOLVED",
        task = comment.severity == "BLOCKER",
        notes = collect_notes(comment, 0, {}),
    }
    if anchor then
        thread.path = anchor.path
        thread.side = anchor.fileType == "FROM" and "a" or "b"
        thread.line = anchor.line or 1
        -- A comment on one commit counts lines in that commit, not in this diff.
        if anchor.orphaned or (anchor.diffType or "EFFECTIVE") ~= "EFFECTIVE" then
            thread.place = "outdated"
        else
            thread.place = anchor.line and "line" or "file"
        end
    end
    return thread
end

local function in_diff(thread)
    return thread.place == "line" or thread.place == "file"
end

local function wrap(text, width)
    local lines = {}
    for _, paragraph in ipairs(vim.split(vim.trim(text), "\n")) do
        local line = ""
        for word in paragraph:gsub("\t", "    "):gmatch("%s*%S+") do
            if line ~= "" and vim.fn.strdisplaywidth(line .. word) > width then
                lines[#lines + 1] = line
                word = vim.trim(word)
                line = ""
            end
            line = line .. word
        end
        lines[#lines + 1] = line
    end
    return lines
end

local function badge(thread)
    return (thread.task and " · task" or "")
        .. (thread.resolved and " · resolved" or "")
        .. (thread.place == "file" and " · whole file" or "")
end

local function virtual_lines(thread, width)
    local bar_hl = thread.resolved and "Comment" or thread.task and "DiagnosticWarn" or "DiagnosticInfo"
    local text_hl = thread.resolved and "Comment" or "Normal"
    local lines = {}
    for i, note in ipairs(thread.notes) do
        local bar = { "  ┃ " .. ("  "):rep(note.depth), bar_hl }
        lines[#lines + 1] = {
            bar,
            { (note.depth > 0 and "↳ " or "") .. note.author, bar_hl },
            { " · " .. note.age .. (i == 1 and badge(thread) or ""), "Comment" },
        }
        for _, line in ipairs(wrap(note.text, math.max(20, width - 6 - 2 * note.depth))) do
            lines[#lines + 1] = { bar, { line, text_hl } }
        end
    end
    return lines
end

local function current_view()
    local view = require("diffview.lib").get_current_view()
    return view and view.cur_entry and view.cur_layout and view
end

local function render()
    local view = current_view()
    if not view then
        return
    end
    for _, side in ipairs({ "a", "b" }) do
        local pane = view.cur_layout[side]
        local buf = pane and pane.file and pane.file.bufnr
        if buf and vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_win_is_valid(pane.id) then
            vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
            local width = vim.api.nvim_win_get_width(pane.id) - vim.fn.getwininfo(pane.id)[1].textoff
            for _, thread in ipairs(visible and threads or {}) do
                if in_diff(thread) and thread.path == view.cur_entry.path and thread.side == side then
                    vim.api.nvim_buf_set_extmark(
                        buf,
                        NS,
                        math.min(thread.line, vim.api.nvim_buf_line_count(buf)) - 1,
                        0,
                        { virt_lines = virtual_lines(thread, width) }
                    )
                end
            end
        end
    end
end

local function put_cursor(view, thread)
    local pane = view.cur_layout[thread.side]
    if not (pane and vim.api.nvim_win_is_valid(pane.id)) then
        return
    end
    vim.api.nvim_set_current_win(pane.id)
    local last = vim.api.nvim_buf_line_count(0)
    vim.api.nvim_win_set_cursor(0, { math.min(thread.line, last), 0 })
    vim.cmd("normal! zvzz")
end

local function go_to(thread)
    local view = current_view()
    if not view then
        return
    end
    if view.cur_entry.path == thread.path then
        put_cursor(view, thread)
        return
    end
    for _, entry in ipairs(view.panel:ordered_file_list()) do
        if entry.path == thread.path then
            view.emitter:on("file_open_post", function()
                -- Diffview moves the focus right after this event.
                vim.schedule(function()
                    put_cursor(view, thread)
                end)
                return true
            end)
            view:set_file(entry, true, true)
            return
        end
    end
    notify(thread.path .. " is not in this diff", vim.log.levels.WARN)
end

-- The threads in the diff in reading order, each with a sortable position.
local function stops(view)
    local file_index = {}
    for i, entry in ipairs(view.panel:ordered_file_list()) do
        file_index[entry.path] = i
    end
    local list = {}
    for _, thread in ipairs(threads) do
        if in_diff(thread) and file_index[thread.path] then
            list[#list + 1] = { at = file_index[thread.path] * 1e7 + thread.line, thread = thread }
        end
    end
    table.sort(list, function(x, y)
        return x.at < y.at
    end)
    return list, file_index
end

local function step(direction)
    local view = current_view()
    if not view then
        return
    end
    local list, file_index = stops(view)
    local line = view.panel:is_focused() and 0 or vim.api.nvim_win_get_cursor(0)[1]
    local here = (file_index[view.cur_entry.path] or 0) * 1e7 + line
    for i = direction > 0 and 1 or #list, direction > 0 and #list or 1, direction do
        if (list[i].at - here) * direction > 0 then
            go_to(list[i].thread)
            return
        end
    end
    notify(direction > 0 and "no more comments below" or "no more comments above")
end

local SECTIONS = {
    { title = "On the code", match = in_diff },
    {
        title = "On the pull request",
        match = function(thread)
            return thread.place == "general"
        end,
    },
    {
        title = "On an older version of the code",
        match = function(thread)
            return thread.place == "outdated"
        end,
    },
}

local function show_list()
    local lines, thread_at = {}, {}
    local function add(line, thread)
        lines[#lines + 1] = line
        thread_at[#lines] = thread
    end
    for _, section in ipairs(SECTIONS) do
        local found = vim.tbl_filter(section.match, threads)
        if #found > 0 then
            add(("# %s (%d)"):format(section.title, #found))
            add("")
        end
        for _, thread in ipairs(found) do
            if thread.path then
                add(("## %s:%d%s"):format(thread.path, thread.line, badge(thread)), thread)
            end
            for i, note in ipairs(thread.notes) do
                local indent = ("  "):rep(note.depth)
                local state = i == 1 and not thread.path and badge(thread) or ""
                add(("%s- **%s** · %s%s"):format(indent, note.author, note.age, state), thread)
                for _, line in ipairs(vim.split(vim.trim(note.text), "\n")) do
                    add(indent .. "  " .. line, thread)
                end
            end
            add("")
        end
    end
    if #lines == 0 then
        notify("no comments")
        return
    end

    local buf, win = require("ui.floats").open({ title = " PR " .. vim.env.LGTM_PR .. " comments ", cursorline = true })
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].filetype = "markdown"
    vim.wo[win].wrap = true
    local function close()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end
    for _, key in ipairs({ "q", "<Esc>" }) do
        vim.keymap.set("n", key, close, { buffer = buf, desc = "Close the list" })
    end
    vim.keymap.set("n", "<CR>", function()
        local thread = thread_at[vim.api.nvim_win_get_cursor(win)[1]]
        if thread and in_diff(thread) then
            close()
            go_to(thread)
        end
    end, { buffer = buf, desc = "Go to the comment in the diff" })
end

local function report()
    local count = { line = 0, file = 0, general = 0, outdated = 0 }
    for _, thread in ipairs(threads) do
        count[thread.place] = count[thread.place] + 1
    end
    if #threads == 0 then
        notify("no comments")
        return
    end
    notify(
        ("%d on the code, %d general, %d outdated. \\rl lists them"):format(
            count.line + count.file,
            count.general,
            count.outdated
        )
    )
end

-- Newest first and in pages. A thread is one activity, its replies are inside.
local function fetch(start, found, seen)
    local path = ("pull-requests/%s/activities?limit=%d&start=%d"):format(vim.env.LGTM_PR, PAGE, start)
    require("features.review").zsh({ "_lgtm_api", path }, function(result)
        local ok, page = pcall(vim.json.decode, result.stdout or "", { luanil = { object = true, array = true } })
        if result.code ~= 0 or not ok then
            local why = vim.trim(result.stderr or "")
            notify("cannot load the comments. " .. (why ~= "" and why or "No answer"), vim.log.levels.WARN)
            return
        end
        for _, activity in ipairs(page.values) do
            local comment = activity.comment
            if activity.action == "COMMENTED" and comment and not seen[comment.id] then
                seen[comment.id] = true
                table.insert(found, 1, to_thread(activity))
            end
        end
        if not page.isLastPage and page.nextPageStart then
            fetch(page.nextPageStart, found, seen)
            return
        end
        for i, thread in ipairs(found) do
            thread.key = ("%s:%07d:%05d"):format(thread.path or "", thread.line or 0, i)
        end
        table.sort(found, function(x, y)
            return x.key < y.key
        end)
        threads = found
        render()
        report()
    end)
end

function M.start()
    vim.api.nvim_create_autocmd("User", {
        group = vim.api.nvim_create_augroup("PrComments", { clear = true }),
        pattern = "DiffviewDiffBufWinEnter",
        callback = vim.schedule_wrap(render),
        desc = "Show the pull request's comments",
    })
    vim.api.nvim_create_autocmd("WinResized", { group = "PrComments", callback = render, desc = "Wrap them again" })

    vim.keymap.set("n", "]r", function()
        step(1)
    end, { desc = "Next review comment" })
    vim.keymap.set("n", "[r", function()
        step(-1)
    end, { desc = "Previous review comment" })
    vim.keymap.set("n", "<leader>rl", show_list, { desc = "List the review comments" })
    vim.keymap.set("n", "<leader>rt", function()
        visible = not visible
        render()
    end, { desc = "Hide or show the review comments" })

    fetch(0, {}, {})
end

return M
