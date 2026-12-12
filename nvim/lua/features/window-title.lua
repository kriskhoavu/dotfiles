-- Names the terminal title and the tmux window after the current buffer.
local api = vim.api
local fn = vim.fn

vim.opt.title = true

local function current_buffer_title()
    local name = fn.expand("%:t")
    if name == "" then
        name = fn.fnamemodify(fn.getcwd(), ":t")
    end
    return name:gsub("[\r\n\t]", " ")
end

local last_tmux_title = nil
local has_tmux = vim.env.TMUX and vim.env.TMUX_PANE and fn.executable("tmux") == 1
local rename_seq = 0

-- Async: two blocking tmux calls cost ~30ms per buffer switch.
local function rename_tmux_window(title)
    rename_seq = rename_seq + 1
    local seq, pane = rename_seq, vim.env.TMUX_PANE
    vim.system({ "tmux", "display-message", "-p", "-t", pane, "#{@manual_name}" }, { text = true }, function(r)
        if seq ~= rename_seq or r.code ~= 0 or vim.trim(r.stdout) == "1" then
            return
        end
        vim.system({ "tmux", "rename-window", "-t", pane, title })
    end)
end

local function sync_window_titles()
    local title = current_buffer_title()
    vim.opt.titlestring = title

    if has_tmux and title ~= last_tmux_title then
        rename_tmux_window(title)
        last_tmux_title = title
    end
end

api.nvim_create_autocmd({ "BufEnter", "BufWinEnter", "WinEnter", "BufFilePost" }, {
    group = api.nvim_create_augroup("dynamic_terminal_title", { clear = true }),
    callback = sync_window_titles,
})
