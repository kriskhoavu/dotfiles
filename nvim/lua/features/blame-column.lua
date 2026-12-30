-- \hB: date and author left of every line number, as IntelliJ's "Annotate". The
-- ground tells the age: green is the newest commit of the file, red the oldest.
local api = vim.api
local M = {}

local MAX_AUTHOR = 12
local SHADES = 9
local UNCOMMITTED = ("0"):rep(40)
local COLUMN = "%{%v:lua.require'features.blame-column'.text()%}%C%s%=%l "

local group = api.nvim_create_augroup("blame_column", { clear = true })

-- Per buffer: `lines` has the text of each line, false for a line that is not
-- committed. `empty` is as wide as those texts.
local shown = {}
local attached = {}

-- One word, as IntelliJ: the last name of "First Last" or "Last, First".
local function short_name(author)
    local name = author:match("^([^,]+),") or author:match("(%S+)%s*$") or author
    return vim.fn.strcharpart(name, 0, MAX_AUTHOR)
end

local function pad(text, width)
    return text .. (" "):rep(width - vim.fn.strdisplaywidth(text))
end

-- "BlameColumn1" is the newest, "BlameColumn9" the oldest.
local function set_highlights()
    local c = require("ui.theme-mode").colors
    local function rgb(hex)
        return { tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) }
    end
    local middle = (SHADES + 1) / 2
    for i = 1, SHADES do
        local from = rgb(i < middle and c.blame_newest or c.blame_middle)
        local to = rgb(i < middle and c.blame_middle or c.blame_oldest)
        local part = ((i - 1) % (middle - 1)) / (middle - 1)
        if i == SHADES then
            part = 1
        end
        local mix = {}
        for k = 1, 3 do
            mix[k] = math.floor(from[k] + (to[k] - from[k]) * part + 0.5)
        end
        api.nvim_set_hl(0, "BlameColumn" .. i, { fg = c.blame_fg, bg = ("#%02x%02x%02x"):format(unpack(mix)) })
    end
end

-- git names a commit's author and date only the first time.
local function parse(output)
    local commits, order, commit = {}, {}, nil
    for line in vim.gsplit(output, "\n", { plain = true }) do
        local sha = line:match("^(%x+) %d+ %d+")
        if line:sub(1, 1) == "\t" then
            order[#order + 1] = commit
        elseif sha and #sha >= 40 then
            commits[sha] = commits[sha] or { sha = sha, time = 0, author = "" }
            commit = commits[sha]
        elseif commit then
            local key, value = line:match("^(%S+) (.*)$")
            if key == "author" then
                commit.author = value
            elseif key == "author-time" then
                commit.time = tonumber(value)
            end
        end
    end

    local by_age, width = {}, 0
    for sha, c in pairs(commits) do
        if not vim.startswith(sha, UNCOMMITTED) then
            c.author = short_name(c.author)
            width = math.max(width, vim.fn.strdisplaywidth(c.author))
            by_age[#by_age + 1] = c
        end
    end
    table.sort(by_age, function(x, y)
        return x.time > y.time
    end)
    for rank, c in ipairs(by_age) do
        local shade = 1 + math.floor((rank - 1) / math.max(#by_age - 1, 1) * (SHADES - 1) + 0.5)
        local text = (" %-8s %s "):format(os.date("%-d/%-m/%y", c.time), pad(c.author, width))
        -- A "%" in a name would start a statuscolumn item.
        c.text = ("%%#BlameColumn%d#%s%%*"):format(shade, (text:gsub("%%", "%%%%")))
    end

    local lines = {}
    for i, c in ipairs(order) do
        lines[i] = c.text or false
    end
    return { lines = lines, empty = (" "):rep(width + 11) }
end

local function redraw(buf)
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        api.nvim__redraw({ win = win, statuscolumn = true, valid = false })
    end
end

-- The bytes that a write would put on disk, or git sees a change in every line.
local function contents(buf)
    local eol = vim.bo[buf].fileformat == "dos" and "\r\n" or "\n"
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), eol)
    return vim.bo[buf].endofline and text .. eol or text
end

local function load(buf, on_done)
    -- The real path: git does not follow a symlink.
    local path = vim.uv.fs_realpath(api.nvim_buf_get_name(buf))
    if not path then
        on_done(nil, "this is not a file on disk")
        return
    end
    local tick = api.nvim_buf_get_changedtick(buf)
    local args, stdin = { "git", "blame", "--porcelain" }, nil
    if vim.bo[buf].modified then
        vim.list_extend(args, { "--contents", "-" })
        stdin = contents(buf)
    end
    vim.list_extend(args, { "--", vim.fs.basename(path) })
    vim.system(
        args,
        { cwd = vim.fs.dirname(path), stdin = stdin, text = true },
        vim.schedule_wrap(function(result)
            if not api.nvim_buf_is_valid(buf) then
                return
            end
            if result.code ~= 0 then
                on_done(nil, vim.split(vim.trim(result.stderr), "\n")[1])
            elseif api.nvim_buf_get_changedtick(buf) ~= tick then
                load(buf, on_done)
            else
                on_done(parse(result.stdout))
            end
        end)
    )
end

local function refresh(buf)
    load(buf, function(blame)
        if blame and shown[buf] then
            shown[buf] = blame
            redraw(buf)
        end
    end)
end

local function hide(buf)
    shown[buf] = nil
    api.nvim_clear_autocmds({ group = group, buffer = buf })
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        vim.wo[win][0].statuscolumn = ""
    end
end

-- Keeps the texts on their lines while you edit. A changed line becomes empty.
local function on_lines(_, buf, _, first, last_old, last_new)
    local lines = shown[buf] and shown[buf].lines
    if not lines then
        return
    end
    if last_old ~= last_new then
        local tail = vim.list_slice(lines, last_old + 1)
        for i = #lines, first + 1, -1 do
            lines[i] = nil
        end
        for i, text in ipairs(tail) do
            lines[last_new + i] = text
        end
    end
    for i = first + 1, last_new do
        lines[i] = false
    end
end

-- One attach for each buffer: with two, a new line would move the texts twice.
local function follow_edits(buf)
    if attached[buf] then
        return
    end
    attached[buf] = api.nvim_buf_attach(buf, false, {
        on_lines = on_lines,
        on_reload = function()
            if shown[buf] then
                refresh(buf)
            end
        end,
        -- ":edit" detaches too, and then the buffer is still there.
        on_detach = function()
            attached[buf] = nil
            vim.schedule(function()
                if not shown[buf] then
                    return
                elseif api.nvim_buf_is_loaded(buf) then
                    follow_edits(buf)
                    refresh(buf)
                elseif api.nvim_buf_is_valid(buf) then
                    hide(buf)
                else
                    shown[buf] = nil
                end
            end)
        end,
    })
end

-- For 'statuscolumn': runs for each drawn line, so it only reads the table. The
-- window that is drawn is the current one here.
function M.text()
    local blame = shown[api.nvim_get_current_buf()]
    if not blame then
        return ""
    end
    return vim.v.virtnum == 0 and blame.lines[vim.v.lnum] or blame.empty
end

local function show(buf, blame)
    set_highlights()
    shown[buf] = blame
    follow_edits(buf)
    api.nvim_clear_autocmds({ group = group, buffer = buf })
    api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "FocusGained" }, {
        group = group,
        buffer = buf,
        callback = function()
            refresh(buf)
        end,
    })
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        vim.wo[win][0].statuscolumn = COLUMN
    end
end

function M.toggle()
    local buf = api.nvim_get_current_buf()
    -- A window that opened the buffer later may not have the column yet.
    if shown[buf] and vim.wo.statuscolumn == COLUMN then
        hide(buf)
        return
    end
    load(buf, function(blame, err)
        if blame then
            show(buf, blame)
        else
            vim.notify("blame: " .. err, vim.log.levels.WARN)
        end
    end)
end

return M
