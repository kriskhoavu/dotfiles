-- checktime raises E11 in the command-line window.
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
    callback = function()
        if vim.fn.getcmdwintype() == "" then
            vim.cmd.checktime()
        end
    end,
})

-- Write only this buffer: each write starts a jdtls build.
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
