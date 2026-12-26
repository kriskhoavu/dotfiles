return {
    "rmagatti/auto-session",
    lazy = false,
    -- Not in a tool tab (features/tool-tab.lua): a restored file kept nvim open
    -- after the tool closed, and the exit saved over the project's session.
    -- cond, not enabled: lazy.nvim treats a disabled plugin as removed, so
    -- :Lazy clean in a tool tab would delete it.
    cond = vim.env.NVIM_TOOL_TAB == nil,
    opts = {
        session_lens = { load_on_setup = false },
        suppressed_dirs = { "~/", "~/Downloads", "/tmp" },
        auto_save = true,
        -- :restart starts clean. Restoring here revives buffers and warns W325.
        auto_restore = vim.v.startreason ~= "restart",
        pre_save_cmds = {
            function()
                if package.loaded["neo-tree"] then
                    pcall(vim.cmd, "Neotree close")
                end
            end,
        },
        post_restore_cmds = {
            -- A saved :tcd overrides the session cwd. :cd clears it, so none is saved.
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
            -- Re-edit so BufRead fires and LSP attaches.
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
