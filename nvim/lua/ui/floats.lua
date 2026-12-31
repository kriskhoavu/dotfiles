local M = {}

local function set_highlights()
    local c = require("ui.tab-chips").colors()
    vim.api.nvim_set_hl(0, "FloatChrome", { fg = c.overlay_1, bg = c.bg })
    vim.api.nvim_set_hl(0, "FloatChromeClose", { fg = c.crust, bg = c.red, bold = true })
    vim.api.nvim_set_hl(0, "FloatChromeCloseCap", { fg = c.red, bg = c.bg })
end

set_highlights()
vim.api.nvim_create_autocmd("ColorScheme", { callback = set_highlights, desc = "Float chrome highlights" })

local function size_in_cells(value, total, fallback)
    value = value or fallback
    if value <= 1 then
        return math.floor(total * value)
    end
    return math.min(math.floor(value), total)
end

-- Override global Ctrl-hjkl and Alt keys per buffer, or focus leaves the float.
function M.keep_focus_inside(buf, label, nav)
    local tmux_nav = require("features.tmux-navigation")
    for _, key in ipairs({ "h", "j", "k", "l" }) do
        vim.keymap.set({ "n", "t" }, "<C-" .. key .. ">", function()
            tmux_nav.select_tmux_pane(key)
        end, {
            buffer = buf,
            silent = true,
            desc = "Tmux pane " .. key .. " (skip nvim windows)",
        })
    end

    local dead = {}

    if nav and nav.jump then
        for i = 0, 9 do
            for _, mod in ipairs({ "A", "C-M" }) do
                vim.keymap.set({ "n", "t" }, "<" .. mod .. "-" .. i .. ">", function()
                    nav.jump(i)
                end, {
                    buffer = buf,
                    silent = true,
                    desc = "Tab " .. i .. " in " .. (label or "this float"),
                })
            end
        end
        require("ui.float-tabs").mark(buf)
    else
        for i = 1, 9 do
            dead[#dead + 1] = "<A-" .. i .. ">"
        end
    end

    if nav and nav.prev and nav.next then
        vim.keymap.set({ "n", "t" }, "<A-h>", nav.prev, {
            buffer = buf,
            silent = true,
            desc = "Previous tab in " .. (label or "this float"),
        })
        vim.keymap.set({ "n", "t" }, "<A-l>", nav.next, {
            buffer = buf,
            silent = true,
            desc = "Next tab in " .. (label or "this float"),
        })
    else
        dead[#dead + 1] = "<A-h>"
        dead[#dead + 1] = "<A-l>"
    end

    for _, key in ipairs(dead) do
        vim.keymap.set({ "n", "t" }, key, "<Nop>", {
            buffer = buf,
            silent = true,
            desc = "Disabled while " .. (label or "this float") .. " is open",
        })
    end
end

-- Winbar clicks can only call a global with a number, so park closers by id.
local closers = {}
local next_id = 0

function _G.FloatsCloseClick(id)
    local closer = closers[id]
    if closer then
        closer()
    end
end

function M.close_segment(win, buf, opts)
    opts = opts or {}
    next_id = next_id + 1
    local id = next_id

    closers[id] = function()
        if opts.on_close then
            opts.on_close()
            return
        end
        local w = type(win) == "function" and win() or win
        if w and vim.api.nvim_win_is_valid(w) then
            vim.api.nvim_win_close(w, true)
        end
    end

    if buf then
        vim.api.nvim_create_autocmd("BufWipeout", {
            buffer = buf,
            once = true,
            callback = function()
                closers[id] = nil
            end,
        })
    end

    local chips = require("ui.tab-chips")
    return "%"
        .. id
        .. "@v:lua.FloatsCloseClick@"
        .. "%#FloatChromeCloseCap#"
        .. chips.CAP_LEFT
        .. "%#FloatChromeClose# \u{f00d} "
        .. "%#FloatChromeCloseCap#"
        .. chips.CAP_RIGHT
        .. "%X%#FloatChrome# "
end

function M.close_button(win, buf, opts)
    local function window_id()
        return type(win) == "function" and win() or win
    end

    local left = opts.close_label and ("%#FloatChrome# " .. opts.close_label .. " ") or ""
    local winbar = left .. "%#FloatChrome#%=" .. M.close_segment(win, buf, opts)

    local function paint()
        local w = window_id()
        if w and vim.api.nvim_win_is_valid(w) then
            vim.wo[w].winbar = winbar
        end
    end
    paint()

    -- Repaint after core/terminal-keys.lua blanks the terminal winbar.
    vim.api.nvim_create_autocmd({ "TermOpen", "BufEnter", "WinEnter" }, {
        buffer = buf,
        callback = paint,
        desc = "Repaint the float's close button",
    })

    -- Returned: these autocmds fire inside nvim_open_win, before the win id exists.
    return paint
end

-- scrolloff 0: sidescrolloff 5 cuts lazygit's left border.
local function apply_float_options(win, opts)
    vim.wo[win].sidescrolloff = 0
    vim.wo[win].scrolloff = 0

    local winhl = opts.winhighlight
    if winhl == nil then
        winhl = require("ui.tab-chips").WINHIGHLIGHT
    end
    if winhl then
        vim.wo[win].winhighlight = winhl
    end
    if opts.cursorline ~= nil then
        vim.wo[win].cursorline = opts.cursorline
        vim.wo[win].cursorlineopt = "line"
    end
end

-- Open a centred float. Returns buf, win.
--   width/height  editor ratio (default 0.9), or cells if > 1
--   modal         keep focus inside (default true)
--   nav           { prev, next, jump } tab keys, named by label
--   winhighlight  false keeps the editor's ground
--   close         clickable X in the winbar (costs a row)
--   on_close      what the X does (default: close the window)
function M.open(opts)
    opts = opts or {}

    local height = size_in_cells(opts.height, vim.o.lines, 0.9)
    local width = size_in_cells(opts.width, vim.o.columns, 0.9)
    local buf = (opts.buf and vim.api.nvim_buf_is_valid(opts.buf)) and opts.buf or vim.api.nvim_create_buf(false, true)

    local config = {
        relative = "editor",
        row = math.floor((vim.o.lines - height) / 2),
        col = math.floor((vim.o.columns - width) / 2),
        height = height,
        width = width,
        style = opts.style or "minimal",
        border = opts.border or "rounded",
    }
    if opts.title then
        config.title = opts.title
        config.title_pos = opts.title_pos or "center"
    end

    local win = vim.api.nvim_open_win(buf, opts.enter ~= false, config)
    apply_float_options(win, opts)

    if opts.modal ~= false then
        M.keep_focus_inside(buf, opts.label, opts.nav)
    end

    if opts.close then
        M.close_button(win, buf, opts)
    end

    return buf, win
end

function M.show_buffer(win, buf, opts)
    opts = opts or {}
    vim.api.nvim_win_set_buf(win, buf)
    apply_float_options(win, opts)
    if opts.modal ~= false then
        M.keep_focus_inside(buf, opts.label, opts.nav)
    end
end

return M
