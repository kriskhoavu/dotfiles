return {
    "navarasu/onedark.nvim",
    priority = 1000,
    lazy = false,
    config = function()
        local mode = require("ui.theme-mode")
        local c = mode.colors

        -- Hues read thinner on the pale ground, so light mode uses bold.
        local bold = mode.is_light and "bold" or "none"

        -- The palette misses these: plugin literals and a bg-only title bar.
        local neotree_chrome = mode.is_light
                and {
                    NeoTreeTitleBar = { fg = c.ink, bg = c.ramp_4 },
                    NeoTreeTabActive = { fg = c.ink, bg = c.ramp_0, bold = true },
                    NeoTreeTabInactive = { fg = c.muted, bg = c.ramp_2 },
                    NeoTreeTabSeparatorActive = { fg = c.ramp_0, bg = c.ramp_0 },
                    NeoTreeTabSeparatorInactive = { fg = c.ramp_2, bg = c.ramp_2 },

                    RenderMarkdownH1Bg = { bg = "#ffc0c0" },
                    RenderMarkdownH2Bg = { bg = "#d0ffd0" },
                    RenderMarkdownH3Bg = { bg = "#fff0b0" },
                    RenderMarkdownH4Bg = { bg = "#d0e4ff" },
                    RenderMarkdownH5Bg = { bg = "#ead4ff" },
                    RenderMarkdownH6Bg = { bg = "#c8f0ec" },
                    RenderMarkdownCode = { bg = "#cec0b0" },
                    RenderMarkdownCodeInline = { bg = "#ffe0e0" },
                    -- onedark draws these in the ground colour (1.1:1). Use ink instead.
                    Search = { fg = c.ink, bg = "#d3b375" },
                    Visual = { bg = "#d3a184" },
                    PmenuSel = { fg = c.ink, bg = "#d3a184", bold = true },
                    FzfLuaNormal = { fg = c.ink, bg = "#eee7df" },
                    FzfLuaBorder = { fg = "#111110", bg = "#eee7df" },
                    FzfLuaCursorLine = { fg = c.ink, bg = "#d3a184" },
                    -- Normal is transparent, so tmux can show a dark command line.
                    MsgArea = { fg = c.ink, bg = c.ramp_0 },
                }
            or {}
        require("onedark").setup({
            style = mode.is_light and "light" or "dark",
            -- A transparent light mode looks washed out.
            transparent = not mode.is_light,
            code_style = {
                comments = "italic",
                keywords = "none",
                functions = "none",
                strings = "none",
                variables = "none",
            },
            -- One Light's cool greys read as panels on this warm ground.
            colors = mode.is_light and {
                bg0 = c.ramp_0,
                bg1 = c.ramp_1,
                bg2 = c.ramp_2,
                bg3 = c.ramp_3,
                bg_d = c.ramp_4,
                fg = c.ink,
                -- onedark's grey is 2.5:1 on this ground. c.muted is 5:1.
                grey = c.muted,
                light_grey = c.muted_ui,
                bright_orange = "#66291a",
                -- Not the terminal's inks: they made keywords, types and strings one colour.
                red = "#962318",
                green = "#285c08",
                yellow = "#6c4600",
                blue = "#184c9c",
                purple = "#702a92",
                cyan = "#065a5a",
                orange = "#883a00",
                diff_add = "#d0ffd0",
                diff_delete = "#ffe0e0",
                diff_change = "#fff0b0",
                diff_text = "#ffd88a",
            } or {
                bright_orange = "#d19a66",
            },
            highlights = vim.tbl_extend("force", {
                ["@attribute"] = { fg = c.syn_type, fmt = bold },
                ["@attribute.java"] = { fg = c.syn_type, fmt = bold },

                ["@keyword"] = { fg = c.syn_keyword, fmt = bold },
                ["@keyword.java"] = { fg = c.syn_keyword, fmt = bold },
                ["@keyword.modifier"] = { fg = c.syn_keyword, fmt = bold },
                ["@keyword.modifier.java"] = { fg = c.syn_keyword, fmt = bold },
                ["@keyword.type"] = { fg = c.syn_keyword, fmt = bold },
                ["@keyword.type.java"] = { fg = c.syn_keyword, fmt = bold },
                ["@lsp.type.keyword"] = { fg = c.syn_keyword, fmt = bold },
                ["@lsp.type.keyword.java"] = { fg = c.syn_keyword, fmt = bold },
                ["@lsp.type.modifier"] = { fg = c.syn_keyword, fmt = bold },
                ["@lsp.type.modifier.java"] = { fg = c.syn_keyword, fmt = bold },
                ["Keyword"] = { fg = c.syn_keyword, fmt = bold },
                ["Statement"] = { fg = c.syn_keyword, fmt = bold },
                ["StorageClass"] = { fg = c.syn_keyword, fmt = bold },

                ["@type"] = { fg = c.syn_type, fmt = bold },
                ["@type.java"] = { fg = c.syn_type, fmt = bold },
                ["@lsp.type.class"] = { fg = c.syn_type, fmt = bold },
                ["@lsp.type.class.java"] = { fg = c.syn_type, fmt = bold },
                ["@lsp.type.interface"] = { fg = c.syn_type, fmt = bold },
                ["@lsp.type.interface.java"] = { fg = c.syn_type, fmt = bold },

                ["@parameter"] = { fg = c.syn_parameter, fmt = mode.is_light and "bold,italic" or "italic" },
                ["@lsp.type.parameter"] = { fg = c.syn_parameter, fmt = mode.is_light and "bold,italic" or "italic" },
                ["@variable.parameter"] = { fg = c.syn_parameter, fmt = mode.is_light and "bold,italic" or "italic" },
                ["@lsp.type.parameter.java"] = {
                    fg = c.syn_parameter,
                    fmt = mode.is_light and "bold,italic" or "italic",
                },
            }, neotree_chrome),
        })

        -- TUIs match WezTerm. This must run after onedark sets its own.
        if mode.is_light then
            vim.api.nvim_create_autocmd("ColorScheme", {
                pattern = "onedark",
                callback = function()
                    for i = 1, 8 do
                        vim.g["terminal_color_" .. (i - 1)] = c.ansi[i]
                        vim.g["terminal_color_" .. (i + 7)] = c.brights[i]
                    end
                end,
            })
        end
    end,
}
