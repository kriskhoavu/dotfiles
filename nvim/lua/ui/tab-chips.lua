-- Float chips shaped like tmux window tabs.
-- Follow the editor, not tmux: the tmux bar stays dark in light mode.

local M = {}

local DARK = {
    crust = 0x11111b,
    bg = 0x1e1e2e,
    text = 0xcdd6f4,
    surface_0 = 0x313244,
    surface_1 = 0x45475a,
    overlay_1 = 0x7f849c,
    overlay_2 = 0x9399b2,
    current_number_bg = 0x590000,
    current_number_fg = 0xffffff,
    red = 0xf38ba8,
    gold = 0xd8a657,
    green = 0x7bbf6a,
    teal = 0x6fc3bd,
    blue = 0x89b4fa,
    mauve = 0xcba6f7,
}

-- Lighter than the editor, so floats read as lifted.
local LIGHT = {
    crust = 0x111110,
    bg = 0xeee7df,
    border = 0x111110,
    text = 0x111110,
    surface_0 = 0xcfc5b6,
    surface_1 = 0xc3b8a9,
    overlay_1 = 0x292825,
    overlay_2 = 0xb6ac9d,
    current_number_bg = 0x7a2318,
    current_number_fg = 0xfaf9f5,
    red = 0xd97757,
    gold = 0x4b3100,
    green = 0x253b0a,
    teal = 0x0d3a37,
    blue = 0x13304b,
    mauve = 0x4b1c41,
}

local PALETTE = require("ui.theme-mode").is_light and LIGHT or DARK

-- Escapes, not literal glyphs: tools drop private-use codepoints.
M.CAP_LEFT = "\u{e0b6}"
M.CAP_RIGHT = "\u{e0b4}"
local CAP_LEFT, CAP_RIGHT = M.CAP_LEFT, M.CAP_RIGHT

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

-- Own base, not NormalFloat: on that the name blocks vanish.
function M.set_highlights()
    local c = M.colors()
    local hls = {
        TmuxChipKey = { fg = c.number_fg, bg = c.number_bg },
        TmuxChipKeyCap = { fg = c.number_bg, bg = c.bg },
        TmuxChip = { fg = c.text, bg = c.name_bg },
        TmuxChipCap = { fg = c.name_bg, bg = c.bg },

        TmuxChipCurrentKey = { fg = c.current_number_fg, bg = c.current_number_bg },
        TmuxChipCurrentKeyCap = { fg = c.current_number_bg, bg = c.bg },
        TmuxChipCurrent = { fg = c.text, bg = c.current_name_bg },
        TmuxChipCurrentCap = { fg = c.current_name_bg, bg = c.bg },

        TmuxChipFill = { fg = c.overlay_1, bg = c.bg },
        TmuxChipNormal = { fg = c.text, bg = c.bg },
        TmuxChipBorder = { fg = c.border or c.surface_1, bg = c.bg },
        TmuxChipCursorLine = { bg = c.surface_0 },
    }
    for name, val in pairs(hls) do
        vim.api.nvim_set_hl(0, name, val)
    end
end

M.WINHIGHLIGHT = "NormalFloat:TmuxChipNormal,FloatBorder:TmuxChipBorder,CursorLine:TmuxChipCursorLine"

function M.render_tabs(tabs, current, first_index, on_click)
    -- %< goes before the tabs: placed after, it ate the close button.
    local parts = { "%<%#TmuxChipFill# " }
    local n = first_index or 1

    for i, tab in ipairs(tabs) do
        local on = i == current
        local number = n + i - 1
        local key = on and "TmuxChipCurrentKey" or "TmuxChipKey"
        local key_cap = on and "TmuxChipCurrentKeyCap" or "TmuxChipKeyCap"
        local body = on and "TmuxChipCurrent" or "TmuxChip"
        local cap = on and "TmuxChipCurrentCap" or "TmuxChipCap"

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

M.set_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = function()
        M.set_highlights()
    end,
    desc = "Tmux chip highlights",
})

return M
