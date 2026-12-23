-- Editor options and their highlights.
-- Mason's servers and the tree-sitter CLI, without loading mason.
local mason_bin = vim.fn.stdpath("data") .. "/mason/bin"
if not vim.env.PATH:find(mason_bin, 1, true) then
    vim.env.PATH = mason_bin .. ":" .. vim.env.PATH
end

vim.opt.updatetime = 300
-- 600: \? needs Shift after \, and 300 ms timed \ out, so ? started a search.
-- Only gr (LSP references, a prefix of the built-in gra/grn/...) waits this long.
vim.opt.timeoutlen = 600

vim.filetype.add({
    extension = {
        mmd = "markdown",
        mermaid = "markdown",
    },
})

vim.opt.expandtab = true
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.scrolloff = 5
vim.opt.sidescrolloff = 5

vim.opt.number = true
vim.opt.cursorline = true
vim.opt.relativenumber = true

-- Number only: a full cursorline repaints the whole row on every j.
vim.opt.cursorlineopt = "number"

vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.selectmode = "" -- No sticky Select mode after mouse or shift
vim.opt.keymodel = ""

vim.api.nvim_set_hl(0, "LineNrAbove", { fg = "white" })
vim.api.nvim_set_hl(0, "LineNrBelow", { fg = require("ui.theme-mode").colors.linenr_below })
