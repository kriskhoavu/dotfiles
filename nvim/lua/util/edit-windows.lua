-- Windows that are neither floats nor Neo-tree.
local api = vim.api
local M = {}

function M.is_editing(win)
    return api.nvim_win_get_config(win).relative == "" and vim.bo[api.nvim_win_get_buf(win)].filetype ~= "neo-tree"
end

function M.list(tab)
    return vim.tbl_filter(M.is_editing, api.nvim_tabpage_list_wins(tab or 0))
end

-- Leave Neo-tree or a float so the next open keeps the sidebar.
function M.focus(opts)
    opts = opts or {}
    local function fits(win)
        return M.is_editing(win) and (not opts.files_only or vim.bo[api.nvim_win_get_buf(win)].buftype == "")
    end

    local current = api.nvim_get_current_win()
    if fits(current) then
        return current
    end
    for _, win in ipairs(M.list()) do
        if fits(win) then
            api.nvim_set_current_win(win)
            return win
        end
    end
    if opts.split then
        vim.cmd("rightbelow vsplit")
        return api.nvim_get_current_win()
    end
    return nil
end

return M
