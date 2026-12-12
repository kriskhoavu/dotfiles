-- Editing windows: not floating, not the Neo-tree sidebar.
local api = vim.api
local M = {}

function M.is_editing(win)
    return api.nvim_win_get_config(win).relative == ""
        and vim.bo[api.nvim_win_get_buf(win)].filetype ~= "neo-tree"
end

-- Editing windows of a tabpage (default: current), in layout order.
function M.list(tab)
    return vim.tbl_filter(M.is_editing, api.nvim_tabpage_list_wins(tab or 0))
end

-- Move out of Neo-tree or a float into an editing window, so what opens next
-- does not replace the sidebar. Stays put when the current window qualifies.
--   files_only  only windows showing a file buffer (no terminals)
--   split       with no such window, split one off to the right
-- Returns the window, or nil.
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
