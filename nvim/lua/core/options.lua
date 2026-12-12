-- Editor options and the highlights they rely on.
vim.opt.updatetime = 300   -- Faster CursorHold, gitsigns, and swap writes
vim.opt.timeoutlen = 300   -- Faster key sequence completion (leader mappings)

vim.filetype.add({
    extension = {
        mmd = "markdown",
        mermaid = "markdown",
    },
})

vim.opt.expandtab = true -- Insert spaces instead of tabs
vim.opt.tabstop = 4      -- A <Tab> counts for 4 spaces (display width)
vim.opt.shiftwidth = 4   -- Indent size for >>, <<, autoindent
vim.opt.softtabstop = 4  -- <Tab>/<BS> in insert uses 4 spaces
vim.opt.scrolloff = 5
vim.opt.sidescrolloff = 5

vim.opt.number = true         -- Show absolute line numbers
vim.opt.cursorline = true     -- Highlight the current line
vim.opt.relativenumber = true -- Show relative line numbers (great for j/k motions)

-- Highlight the cursor's line number, not the whole row: the row repaints full
-- width on every j, 2475 bytes per keystroke against 1653 here. "both" restores
-- it.
vim.opt.cursorlineopt = "number"

vim.opt.wrap = true           -- Wrap long lines
vim.opt.linebreak = true      -- Wrap at word boundaries (nicer wrapping)
vim.opt.selectmode = ""       -- Avoid sticky Select mode from mouse/shift-selection
vim.opt.keymodel = ""         -- Keep selection behavior predictable

-- Highlights
vim.api.nvim_set_hl(0, "LineNrAbove", { fg = "white" })   -- Line numbers above cursor
vim.api.nvim_set_hl(0, "LineNrBelow", { fg = require("ui.theme-mode").colors.linenr_below }) -- Line numbers below cursor
