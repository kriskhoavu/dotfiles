-- Light or dark, plus colours the colorscheme cannot supply.
-- Read ~/.config/kris-theme, not OSC 11: tmux answers from a stale cache.

local M = {}

local STATE = os.getenv("HOME") .. "/.config/kris-theme"

local function read_state()
    local file = io.open(STATE, "r")
    if not file then
        return "dark"
    end
    local value = file:read("l")
    file:close()
    return value == "light" and "light" or "dark"
end

local appearance = read_state()

M.is_light = appearance == "light"

vim.o.background = appearance

local dark = {
    fill_bg = "#0f1117",
    tab_bg = "#1a1f2b",
    tab_fg = "#7f8ea3",
    visible_bg = "#1f2633",
    visible_fg = "#aab7cf",
    separator = "#344055",
    close_fg = "#7f8ea3",

    active_bg = "NONE",
    inactive_bg = "#080a0f",
    inactive_cursorline = "#11141b",
    active_border = "#6a5324",
    active_border_fg = "#f0e6d0",
    inactive_border = "#3a3f4b",
    active_cursorlinenr = "#ffcc00",
    active_linenr = "#8fa1bd",
    inactive_linenr = "#4b5160",
    -- Ghostty's dark foreground: onedark's fg (#abb2bf) reads dim in a terminal.
    term_fg = "#f6d6b2",

    linenr_below = "#ead84e",

    -- Bitbucket's diff: a line, then the changed words in it.
    diff_add = "#1c3329",
    diff_add_word = "#1a5a40",
    diff_remove = "#42221f",
    diff_remove_word = "#702a22",
    diff_filler = "#2c313a",

    -- IntelliJ's Annotate, by the age of the commit.
    blame_newest = "#30522b",
    blame_middle = "#3e4245",
    blame_oldest = "#4b2f37",
    blame_fg = "#a9b2c0",

    syn_keyword = "#c678dd",
    syn_type = "#e5c07b",
    syn_parameter = "#d19e6b",
}

local light = {
    fill_bg = "#837867",
    tab_bg = "#A39684",
    tab_fg = "#111110",
    visible_bg = "#D8CCBF",
    visible_fg = "#111110",
    separator = "#4F483F",
    close_fg = "#2c2824",

    active_bg = "#D8CCBF",
    inactive_bg = "#CABFB1",
    inactive_cursorline = "#C0B5A7",
    active_border = "#8a5a00",
    active_border_fg = "#ffffff",
    inactive_border = "#B6AC9D",
    active_cursorlinenr = "#D97757",
    active_linenr = "#292825",
    inactive_linenr = "#474742",

    linenr_below = "#66291A",

    diff_add = "#c2dcb8",
    diff_add_word = "#a6d29d",
    diff_remove = "#ebbfb5",
    diff_remove_word = "#e8a79b",
    diff_filler = "#b6ac9d",

    blame_newest = "#a9c796",
    blame_middle = "#c3b8a9",
    blame_oldest = "#dba79c",
    blame_fg = "#111110",

    -- ramp_0 must equal Ghostty's background: Normal is transparent.
    ramp_0 = "#d8ccbf",
    ramp_1 = "#d8cdbd",
    ramp_2 = "#d4c8b9",
    ramp_3 = "#cfc5b6",
    ramp_4 = "#c3b8a9",
    ink = "#111110",
    muted = "#353533",
    muted_ui = "#292825",

    -- Darkened to 5:1+ contrast: One Light's hues sit at 2-3:1.
    syn_keyword = "#702a92",
    syn_type = "#6c4600",
    syn_parameter = "#8a3d12",

    -- Ghostty's light ANSI palette: One Light's hues were too faint.
    ansi = { "#252524", "#af0e1c", "#006609", "#6c4600", "#0051c2", "#702a92", "#065a5a", "#33332e" },
    brights = { "#3d3d3c", "#cb1020", "#00750a", "#845600", "#005de0", "#8634ae", "#076868", "#3f3d38" },
}

M.colors = M.is_light and light or dark

M.selected_bg = M.is_light and "#7a2318" or "#590000"

return M
