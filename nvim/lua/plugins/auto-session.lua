return {
    "rmagatti/auto-session",
    lazy = false,
    opts = {
        session_lens = { load_on_setup = false }, -- no telescope here
        suppressed_dirs = { "~/", "~/Downloads", "/tmp" },
        -- Auto save/restore sessions per cwd
        auto_save = true,
        -- ":restart" means "start over" (lua/features/restart-clean.lua), so restoring here
        -- would pull back the buffers about to be cleared, and re-reading files the
        -- outgoing process still has swapfiles for warns W325 on the way.
        auto_restore = vim.v.startreason ~= "restart",
        -- Close special buffers before saving (Neo-tree, etc.)
        pre_save_cmds = {
            function()
                -- Close Neo-tree so it doesn't interfere with restore
                if package.loaded["neo-tree"] then
                    pcall(vim.cmd, "Neotree close")
                end
            end,
        },
        -- Re-edit the active buffer after restore so BufRead fires and LSP attaches
        post_restore_cmds = {
            -- A session saves each tab's :tcd and restores it over its own `cd`, so
            -- one stray :tcd keeps nvim (and every new terminal) in another folder on
            -- each start. Put every tab back on the global cwd: the folder the session
            -- belongs to. :cd, not :tcd, since :cd also drops the tab-local dir, so
            -- the next save writes no tcd at all.
            function()
                local global = vim.fn.getcwd(-1, -1)
                local cur = vim.api.nvim_get_current_tabpage()
                for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
                    if vim.fn.haslocaldir(-1, vim.api.nvim_tabpage_get_number(tab)) == 1 then
                        vim.api.nvim_set_current_tabpage(tab)
                        vim.cmd.cd(vim.fn.fnameescape(global))
                    end
                end
                vim.api.nvim_set_current_tabpage(cur)
            end,
            function()
                local bufname = vim.api.nvim_buf_get_name(0)
                if bufname ~= "" and vim.fn.filereadable(bufname) == 1 then
                    vim.cmd("edit")
                end
            end,
        },
        bypass_save_filetypes = { "alpha", "dashboard", "lazy", "mason", "terminal" },
    },
}
