-- Treesitter highlighting and folds when a parser exists, regex syntax otherwise.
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

-- za folds a class, function or if. Files open unfolded. A diff keeps its own folds.
local function set_folds(buf)
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        if not vim.wo[win].diff then
            local wo = vim.wo[win][0]
            wo.foldmethod = "expr"
            wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
            wo.foldlevel = 99
        end
    end
end

local group = vim.api.nvim_create_augroup("Highlighting", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
    group = group,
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
            set_folds(buf)
            return
        end
        vim.bo[buf].syntax = args.match
    end,
})

-- A session sets the fold options that it was saved with, after FileType.
vim.api.nvim_create_autocmd("SessionLoadPost", {
    group = group,
    callback = function()
        for buf in pairs(vim.treesitter.highlighter.active) do
            set_folds(buf)
        end
    end,
})

return { TREESITTER_LANGUAGES = TREESITTER_LANGUAGES }
