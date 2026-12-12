-- Hide $TMUX: the nvim terminal cannot decode tmux-wrapped OSC 52.
local M = {}

-- jobstart cannot unset a variable, and empty reads as not in tmux.
M.job_env = { TMUX = "", TMUX_PANE = "" }

function M.without_tmux(fn)
    local tmux, pane = vim.env.TMUX, vim.env.TMUX_PANE
    vim.env.TMUX, vim.env.TMUX_PANE = nil, nil

    local ok, result = pcall(fn)

    vim.env.TMUX, vim.env.TMUX_PANE = tmux, pane
    if not ok then
        error(result, 0)
    end
    return result
end

return M
