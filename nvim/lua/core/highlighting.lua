-- Treesitter highlighting when a parser exists, regex syntax otherwise.
-- "syntax manual" stops the regex syntax from loading first and being thrown away.

vim.cmd("syntax manual")

local TREESITTER_LANGUAGES = {
    "bash",
    "go",
    "gomod",
    "gosum",
    "groovy",
    "helm",
    "html",
    "java",
    "javascript",
    "json",
    "kotlin",
    "lua",
    "markdown",
    "markdown_inline",
    "query",
    "tsx",
    "typescript",
    "vim",
    "vimdoc",
    "yaml",
}

vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("Highlighting", { clear = true }),
    callback = function(args)
        local buf = args.buf
        if vim.b[buf].bigfile or vim.bo[buf].buftype == "terminal" then
            return
        end
        local lang = vim.treesitter.language.get_lang(args.match)
        local supported = lang and vim.tbl_contains(TREESITTER_LANGUAGES, lang)
        local active = vim.treesitter.highlighter.active[buf]
        -- Helm files are yaml first, then helm: drop the yaml highlighter.
        if active and active.tree:lang() ~= lang then
            vim.treesitter.stop(buf)
            active = nil
        end
        -- The markdown ftplugin may have started it already.
        if supported and (active or pcall(vim.treesitter.start, buf, lang)) then
            vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            return
        end
        vim.bo[buf].syntax = args.match
    end,
})

return { TREESITTER_LANGUAGES = TREESITTER_LANGUAGES }
