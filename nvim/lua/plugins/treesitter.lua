return {
    "nvim-treesitter/nvim-treesitter",
    event = { "BufReadPost", "BufNewFile" },
    build = ":TSUpdate",
    config = function()
        local ts = require("nvim-treesitter")
        ts.setup()

        -- main's setup() ignores ensure_installed. core.highlighting starts the highlighter.
        local languages = require("core.highlighting").TREESITTER_LANGUAGES

        local installed = ts.get_installed()
        local missing = vim.tbl_filter(function(lang)
            return not vim.tbl_contains(installed, lang)
        end, languages)
        if #missing > 0 then
            ts.install(missing)
        end
    end,
}
