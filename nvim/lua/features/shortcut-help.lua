local function find_shortcuts_file()
    local config_dir = vim.fn.resolve(vim.fn.stdpath("config"))
    local candidates = {
        vim.fn.fnamemodify(config_dir, ":h") .. "/SHORTCUTS.md",
        vim.fn.getcwd() .. "/SHORTCUTS.md",
        vim.fn.expand("~/Personal/01. happy-learning/Kris/dotfiles/SHORTCUTS.md"),
    }

    for _, path in ipairs(candidates) do
        if vim.fn.filereadable(path) == 1 then
            return path
        end
    end
end

local chips = require("ui.tab-chips")
local floats = require("ui.floats")

local SHORT_LABEL = {
    ["macOS Window Pairing"] = "macOS",
    ["Zsh Navigation"] = "Zsh",
    ["Git Stuff"] = "Git",
    ["Development And AI CLI Helpers"] = "Dev & AI",
    ["IdeaVim And IntelliJ"] = "IdeaVim",
}

local function parse_sections(path)
    local sections, preamble = {}, {}

    for _, line in ipairs(vim.fn.readfile(path)) do
        local heading = line:match("^## (.+)$")
        if heading then
            sections[#sections + 1] = {
                title = heading,
                label = SHORT_LABEL[heading] or heading:match("^(%S+)"),
                lines = {},
            }
        elseif #sections > 0 then
            table.insert(sections[#sections].lines, line)
        else
            table.insert(preamble, line)
        end
    end

    if sections[1] then
        sections[1].intro = preamble
    end
    return sections
end

local help = { win = -1, bufs = {}, current = 1, sections = nil }

local help_show

local help_nav = {
    prev = function()
        help_show((help.current - 2) % #help.sections + 1)
    end,
    next = function()
        help_show(help.current % #help.sections + 1)
    end,
    jump = function(n)
        help_show(n)
    end,
}

-- Wipe buffers or they pile up.
local function help_close()
    if vim.api.nvim_win_is_valid(help.win) then
        vim.api.nvim_win_close(help.win, true)
    end
    help.win = -1
    local stale = help.bufs
    help.bufs = {}
    vim.schedule(function()
        for _, b in pairs(stale) do
            if vim.api.nvim_buf_is_valid(b) then
                pcall(vim.api.nvim_buf_delete, b, { force = true })
            end
        end
    end)
end

local function help_render()
    if not vim.api.nvim_win_is_valid(help.win) then
        return
    end

    local tabs = {}
    for _, section in ipairs(help.sections) do
        tabs[#tabs + 1] = { label = section.label }
    end
    -- Once only: redraws would leak.
    help.close_x = help.close_x
        or floats.close_segment(function()
            return help.win
        end, nil, { on_close = help_close })

    vim.wo[help.win].winbar = chips.render_tabs(tabs, help.current, 1, "ShortcutHelpTabClick") .. help.close_x
end

function _G.ShortcutHelpTabClick(index)
    help_show(index)
end

-- Buffer line of section line j: help_show puts "", the intro, "# title", "" first.
local function buffer_lnum(idx, j)
    local intro = help.sections[idx].intro
    return 3 + (intro and #intro or 0) + j
end

-- `/`: search every section at once, then jump to the chosen line.
local function help_search()
    local entries = {}
    for idx, section in ipairs(help.sections) do
        for j, line in ipairs(section.lines) do
            -- Skip blank lines and table separator rows.
            if line:find("%S") and not line:match("^%s*|[%s%-:|]+|%s*$") then
                local text = vim.trim(line:gsub("%s%s+", " "))
                entries[#entries + 1] = ("%d:%d\t%-10s %s"):format(idx, j, section.label, text)
            end
        end
    end

    require("fzf-lua").fzf_exec(entries, {
        prompt = "Shortcuts> ",
        -- Exact substrings: a fuzzy "\hp" matches almost every row.
        fzf_opts = { ["--exact"] = true, ["--delimiter"] = "\t", ["--with-nth"] = "2..", ["--no-sort"] = true },
        winopts = { preview = { hidden = true } },
        actions = {
            ["default"] = function(selected)
                local idx, j = (selected[1] or ""):match("^(%d+):(%d+)\t")
                if not idx or not vim.api.nvim_win_is_valid(help.win) then
                    return
                end
                vim.api.nvim_set_current_win(help.win)
                help_show(tonumber(idx))
                vim.api.nvim_win_set_cursor(help.win, { buffer_lnum(tonumber(idx), tonumber(j)), 0 })
                vim.cmd("normal! zz")
                -- Highlight the query, and let n / N walk it inside the section.
                local ok, query = pcall(require("fzf-lua").get_last_query)
                if ok and query and query ~= "" then
                    vim.fn.setreg("/", "\\V" .. vim.fn.escape(query, "\\"))
                    vim.o.hlsearch = true
                end
            end,
        },
    })
end

function help_show(idx)
    if not vim.api.nvim_win_is_valid(help.win) or not help.sections[idx] then
        return
    end
    help.current = idx

    local buf = help.bufs[idx]
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
        local section = help.sections[idx]
        buf = vim.api.nvim_create_buf(false, true)
        help.bufs[idx] = buf

        local lines = { "" }
        if section.intro then
            vim.list_extend(lines, section.intro)
        end
        vim.list_extend(lines, { "# " .. section.title, "" })
        vim.list_extend(lines, section.lines)
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

        vim.bo[buf].filetype = "markdown"
        vim.bo[buf].modifiable = false
        vim.bo[buf].buflisted = false

        local close = help_close

        vim.keymap.set("n", "q", close, { buffer = buf, silent = true, desc = "Close shortcut help" })
        vim.keymap.set("n", "<Esc>", close, { buffer = buf, silent = true, desc = "Close shortcut help" })
        for i = 1, math.min(#help.sections, 9) do
            vim.keymap.set("n", tostring(i), function()
                help_show(i)
            end, { buffer = buf, silent = true, desc = "Shortcut help: section " .. i })
        end
        vim.keymap.set("n", "/", help_search, { buffer = buf, silent = true, desc = "Shortcut help: search all sections" })
        vim.keymap.set("n", "<Tab>", function()
            help_show(help.current % #help.sections + 1)
        end, { buffer = buf, silent = true, desc = "Shortcut help: next section" })
        vim.keymap.set("n", "<S-Tab>", function()
            help_show((help.current - 2) % #help.sections + 1)
        end, { buffer = buf, silent = true, desc = "Shortcut help: previous section" })
    end

    floats.show_buffer(help.win, buf, { cursorline = true, label = "the shortcut help", nav = help_nav })
    help_render()
end

vim.api.nvim_create_user_command("ShortcutHelp", function()
    local path = find_shortcuts_file()
    if not path then
        vim.notify("SHORTCUTS.md not found", vim.log.levels.WARN)
        return
    end

    if vim.api.nvim_win_is_valid(help.win) then
        vim.api.nvim_win_close(help.win, true)
        help.win = -1
        return
    end

    help.sections = parse_sections(path)
    help.bufs = {}
    if #help.sections == 0 then
        vim.notify("SHORTCUTS.md has no ## sections", vim.log.levels.WARN)
        return
    end

    -- Delete the placeholder below, or it leaks on every open.
    local placeholder = vim.api.nvim_create_buf(false, true)
    local _
    _, help.win = floats.open({
        buf = placeholder,
        width = 0.78,
        height = 0.85,
        label = "the shortcut help",
        cursorline = true,
        nav = help_nav,
    })

    help_show(math.min(help.current, #help.sections))

    if vim.api.nvim_buf_is_valid(placeholder) and vim.api.nvim_get_current_buf() ~= placeholder then
        pcall(vim.api.nvim_buf_delete, placeholder, { force = true })
    end
end, { desc = "Open shortcut help center" })

vim.keymap.set("n", "<leader>?", "<cmd>ShortcutHelp<cr>", { desc = "Open shortcut help center" })
