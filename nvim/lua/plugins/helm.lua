return {
    "towolf/vim-helm",
    lazy = false, -- ftdetect must run first.
    init = function()
        vim.api.nvim_create_autocmd("FileType", {
            pattern = "helm",
            callback = function(args)
                -- Deferred: the yaml syntax loads last and hides the Go template groups.
                vim.schedule(function()
                    if
                        vim.api.nvim_buf_is_valid(args.buf)
                        and vim.bo[args.buf].filetype == "helm"
                        and vim.b[args.buf].current_syntax ~= "helm"
                    then
                        vim.bo[args.buf].syntax = "helm"
                    end
                end)
            end,
        })
    end,
}
