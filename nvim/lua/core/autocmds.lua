-- Editor-wide autocmds: reload, auto-save, and :help in a float.

-- Auto-reload files changed outside of Neovim (autoread is on by default).
-- checktime raises E11 in the command-line window.
-- FocusGained covers edits made in another tmux pane (focus-events is on).
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
    callback = function()
        if vim.fn.getcmdwintype() == "" then
            vim.cmd.checktime()
        end
    end,
})

-- Auto-save. Leaving a buffer writes only that buffer, and only if it changed:
-- :wall wrote every modified buffer, and each write starts a jdtls build and a
-- Neo-tree git status on Discovery. Losing focus still writes them all.
-- BufLeave stays so lazygit (\3) and Diffview see the edit just made.
vim.api.nvim_create_autocmd("BufLeave", {
    callback = function(args)
        local bo = vim.bo[args.buf]
        if
            bo.modified
            and bo.buftype == ""
            and bo.modifiable
            and not bo.readonly
            and vim.api.nvim_buf_get_name(args.buf) ~= ""
        then
            vim.api.nvim_buf_call(args.buf, function()
                vim.cmd("silent! update")
            end)
        end
    end,
})
vim.api.nvim_create_autocmd("FocusLost", { command = "silent! wall" })

-- :help in a non-modal float, not a split.
vim.api.nvim_create_autocmd("FileType", {
    pattern = "help",
    callback = function()
        local buf = vim.api.nvim_get_current_buf()
        vim.cmd("wincmd c")
        require("ui.floats").open({
            buf = buf,
            width = 0.4,
            height = 0.8,
            style = "",
            modal = false,
        })
    end,
})
