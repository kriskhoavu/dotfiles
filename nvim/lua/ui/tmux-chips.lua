-- Float chips shaped like the tmux window tabs (number block, name block,
-- rounded caps), shared by features/org-git.lua and features/shortcut-help.lua.
--
-- Colours follow the editor, not tmux: the tmux bar is dark in both themes, so
-- reading it gave dark-on-dark (1.4:1) in a light editor.

local M = {}

-- Mocha, and a light counterpart on the warmed ramp (see theme-mode).
local DARK = {
    crust = 0x11111b,
    bg = 0x1e1e2e,
    text = 0xcdd6f4,
    surface_0 = 0x313244,
    surface_1 = 0x45475a,
    overlay_1 = 0x7f849c,
    overlay_2 = 0x9399b2,
    current_number_bg = 0x590000, -- the active-window chip, matching WezTerm's tab
    current_number_fg = 0xffffff, -- and the light digit that sits on it
    red = 0xf38ba8,
    -- Accents for chips and floats: 5:1+ on the name block, more on the float.
    gold = 0xd8a657,
    green = 0x7bbf6a,
    teal = 0x6fc3bd,
    blue = 0x89b4fa,
    mauve = 0xcba6f7,
}

-- Floats sit lighter than the editor (#d8ccbf) behind a black border, so they
-- read as lifted; on a step-darker ground they blended in (1.1:1).
local LIGHT = {
    crust = 0x111110,
    bg = 0xeee7df,
    border = 0x111110,
    text = 0x111110,
    surface_0 = 0xcfc5b6,
    surface_1 = 0xc3b8a9,
    overlay_1 = 0x292825,
    overlay_2 = 0xb6ac9d,
    current_number_bg = 0x7a2318, -- the active-window chip, matching WezTerm's tab
    current_number_fg = 0xfaf9f5, -- and the light digit that sits on it
    red = 0xd97757,
    gold = 0x4b3100,
    green = 0x253b0a,
    teal = 0x0d3a37,
    blue = 0x13304b,
    mauve = 0x4b1c41,
}

local PALETTE = require("ui.theme-mode").is_light and LIGHT or DARK

-- Nerd Font half-circles as escapes: literal private-use codepoints get dropped
-- by tools. Exported for the close chip.
M.CAP_LEFT = "\u{e0b6}"
M.CAP_RIGHT = "\u{e0b4}"
local CAP_LEFT, CAP_RIGHT = M.CAP_LEFT, M.CAP_RIGHT

-- Built once: the appearance is fixed for the life of the process.
local cached = nil

function M.colors()
    cached = cached
        or vim.tbl_extend("force", PALETTE, {
            number_bg = PALETTE.overlay_2,
            number_fg = PALETTE.crust,
            name_bg = PALETTE.surface_0,
            current_name_bg = PALETTE.surface_1,
        })
    return cached
end

-- Chips and their ground. Own base, not NormalFloat: on that the name blocks
-- vanish (#31353f vs #313244).
function M.highlights()
    local c = M.colors()
    local hls = {
        TmuxChipKey = { fg = c.number_fg, bg = c.number_bg },
        TmuxChipKeyCap = { fg = c.number_bg, bg = c.bg },
        TmuxChip = { fg = c.text, bg = c.name_bg },
        TmuxChipCap = { fg = c.name_bg, bg = c.bg },

        -- The active chip can be too dark for crust, so its digit has its own colour.
        TmuxChipCurrentKey = { fg = c.current_number_fg, bg = c.current_number_bg },
        TmuxChipCurrentKeyCap = { fg = c.current_number_bg, bg = c.bg },
        TmuxChipCurrent = { fg = c.text, bg = c.current_name_bg },
        TmuxChipCurrentCap = { fg = c.current_name_bg, bg = c.bg },

        TmuxChipFill = { fg = c.overlay_1, bg = c.bg },
        TmuxChipNormal = { fg = c.text, bg = c.bg },
        TmuxChipBorder = { fg = c.border or c.surface_1, bg = c.bg },
        -- Cursor row: one surface up, the same step as inactive -> active tabs.
        TmuxChipCursorLine = { bg = c.surface_0 },
    }
    for name, val in pairs(hls) do
        vim.api.nvim_set_hl(0, name, val)
    end
end

M.WINHIGHLIGHT = "NormalFloat:TmuxChipNormal,FloatBorder:TmuxChipBorder,CursorLine:TmuxChipCursorLine"

-- tabs: { { label = "overview", suffix = "%#Group#..." }, ... }; tabs and
-- `current` are 1-based. `first_index` is the first chip's digit. `on_click`
-- names a global Lua function, called with the clicked chip's number.
-- Geometry matches tmux's window-status-format.
function M.tabline(tabs, current, first_index, on_click)
    -- One cell of ground before the first cap, matching the close chip.
    -- %< (truncate here) goes before the tabs: placed after, it ate the close button.
    local parts = { "%<%#TmuxChipFill# " }
    local n = first_index or 1

    for i, tab in ipairs(tabs) do
        local on = i == current
        local number = n + i - 1
        local key = on and "TmuxChipCurrentKey" or "TmuxChipKey"
        local key_cap = on and "TmuxChipCurrentKeyCap" or "TmuxChipKeyCap"
        local body = on and "TmuxChipCurrent" or "TmuxChip"
        local cap = on and "TmuxChipCurrentCap" or "TmuxChipCap"

        -- The whole chip, caps included, is one click label.
        if on_click then
            parts[#parts + 1] = "%" .. number .. "@v:lua." .. on_click .. "@"
        end
        parts[#parts + 1] = "%#" .. key_cap .. "#" .. CAP_LEFT
        parts[#parts + 1] = "%#" .. key .. "#" .. number .. " "
        parts[#parts + 1] = "%#" .. body .. "# " .. tab.label .. (tab.suffix or "") .. " "
        parts[#parts + 1] = "%#" .. cap .. "#" .. CAP_RIGHT
        if on_click then
            parts[#parts + 1] = "%X"
        end
        parts[#parts + 1] = "%#TmuxChipFill# "
    end

    parts[#parts + 1] = "%#TmuxChipFill#%="
    return table.concat(parts)
end

M.highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = function()
        M.highlights()
    end,
    desc = "Tmux chip highlights",
})

return M
