-- General keymaps that belong to no plugin and no feature module.

vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move selected lines up" })
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move selected lines down" })
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<cr><Esc>", { silent = true, desc = "Clear search highlight" })
vim.keymap.set("s", "<Esc>", "<Esc><Esc>", { silent = true, desc = "Exit select mode" })
vim.keymap.set({ "x", "s" }, "<C-c>", "<Esc>", { silent = true, desc = "Exit visual/select mode" })

local function current_path_from_buffer_or_neotree()
    if vim.bo.filetype == "neo-tree" then
        return require("util.neo-tree-node").path()
    end

    -- A terminal's name is term://..., not a path: use its shell's directory.
    if vim.bo.buftype == "terminal" then
        local ok, pid = pcall(vim.fn.jobpid, vim.b.terminal_job_id)
        if ok then
            local out = vim.fn.system({ "lsof", "-a", "-p", tostring(pid), "-d", "cwd", "-Fn" })
            local cwd = out:match("\nn([^\n]+)")
            if cwd then
                return cwd
            end
        end
        return vim.fn.getcwd()
    end

    local file_path = vim.fn.expand("%:p")
    if file_path == "" then
        return nil
    end
    return file_path
end

-- Open current file in browser
vim.keymap.set("n", "<leader>ob", function()
    local file_path = current_path_from_buffer_or_neotree()
    if not file_path then
        print("No file to open")
        return
    end

    if vim.fn.has("mac") == 1 then
        os.execute("open -a 'Google Chrome' " .. vim.fn.shellescape(file_path) .. " &")
    end
end, { desc = "Open current file in browser (supports NeoTree)" })

-- Open current file in Finder
vim.keymap.set("n", "<leader>of", function()
    local file_path = current_path_from_buffer_or_neotree()
    if not file_path then
        print("No file to open")
        return
    end

    if vim.fn.has("mac") == 1 then
        local cmd = vim.fn.isdirectory(file_path) == 1 and { "open", file_path } or { "open", "-R", file_path }
        vim.system(cmd, { text = true }, function(r)
            if r.code ~= 0 then
                vim.schedule(function()
                    vim.notify("Open in Finder failed: " .. vim.trim(r.stderr or ""), vim.log.levels.ERROR)
                end)
            end
        end)
    end
end, { desc = "Open current file in Finder (supports NeoTree)" })

-- Resize mode (window resizing with hjkl)
vim.keymap.set("n", "<leader>wr", function()
    local ns = vim.api.nvim_create_namespace("resize_mode")

    -- Check if already in resize mode, if so turn off
    if vim.g.resize_mode_active then
        vim.on_key(nil, ns)
        vim.g.resize_mode_active = false
        vim.notify("Resize mode: off")
        return
    end

    vim.g.resize_mode_active = true
    vim.notify("Resize mode: h/j/k/l | <leader>wr or Esc to quit")

    vim.on_key(function(key)
        if key == "h" then
            vim.cmd("vertical resize -5")
        elseif key == "l" then
            vim.cmd("vertical resize +5")
        elseif key == "j" then
            vim.cmd("resize -5")
        elseif key == "k" then
            vim.cmd("resize +5")
        elseif key == "\027" then -- Esc
            vim.on_key(nil, ns)
            vim.g.resize_mode_active = false
            vim.notify("Resize mode: off")
        end
    end, ns)
end, { desc = "Toggle resize mode (hjkl to resize)" })

-- Focus the leftmost editing window in current tab (ignores Neo-tree and floating windows)
local function focus_leftmost_edit_window()
    local candidates = {}
    for _, win in ipairs(require("util.edit-windows").list()) do
        local pos = vim.api.nvim_win_get_position(win)
        table.insert(candidates, { win = win, row = pos[1], col = pos[2] })
    end

    if #candidates == 0 then
        return
    end

    table.sort(candidates, function(a, b)
        if a.col == b.col then
            return a.row < b.row
        end
        return a.col < b.col
    end)

    vim.api.nvim_set_current_win(candidates[1].win)
end

local function focus_leftmost_edit_window_from_insert()
    vim.cmd("stopinsert")
    focus_leftmost_edit_window()
    vim.schedule(function()
        if vim.bo.buftype ~= "terminal" then
            vim.cmd("startinsert")
        end
    end)
end

vim.keymap.set("n", "<leader>`", focus_leftmost_edit_window, { desc = "Focus leftmost split" })
vim.keymap.set("i", "<leader>`", focus_leftmost_edit_window_from_insert, { desc = "Focus leftmost split" })

-- VSCode-like keybindings
-- Cmd+Shift+d: Move current buffer to right split (like VSCode moveEditorToNextGroup/IntelliJ Move to Opposite Group)
vim.keymap.set("n", "<leader>sd", function()
    if vim.bo.filetype == "neo-tree" then
        return
    end
    local current_buf = vim.api.nvim_get_current_buf()
    local edit_windows = require("util.edit-windows")
    local edit_wins = edit_windows.list()
    local current_win = vim.api.nvim_get_current_win()
    if #edit_wins <= 1 then
        -- Only one split: place the current buffer on the right and keep the
        -- other listed buffer on the left.  Do not rely on :bprevious here:
        -- the alternate-buffer history is not guaranteed for file buffers.
        local replacement_buf = vim.fn.bufnr("#")
        if replacement_buf == current_buf or vim.fn.buflisted(replacement_buf) == 0 then
            replacement_buf = nil
            for _, bufinfo in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
                if bufinfo.bufnr ~= current_buf then
                    replacement_buf = bufinfo.bufnr
                    break
                end
            end
        end

        vim.cmd("vsplit")
        local left_win, right_win
        for _, win in ipairs(edit_windows.list()) do
            local col = vim.api.nvim_win_get_position(win)[2]
            if not left_win or col < left_win.col then
                left_win = { id = win, col = col }
            end
            if not right_win or col > right_win.col then
                right_win = { id = win, col = col }
            end
        end

        if replacement_buf and left_win and right_win then
            vim.api.nvim_win_set_buf(left_win.id, replacement_buf)
            vim.api.nvim_win_set_buf(right_win.id, current_buf)
            vim.api.nvim_set_current_win(right_win.id)
        end
    else
        -- Multiple splits: move buffer to the rightmost editing window
        local right_win = edit_wins[#edit_wins]
        if current_win == right_win then
            return
        end
        vim.api.nvim_win_set_buf(right_win, current_buf)
        vim.cmd("bprevious")
        vim.api.nvim_set_current_win(right_win)
    end
end, { desc = "Move buffer to right split" })

-- The reverse of \sd: close this split and land on the leftmost one, which
-- keeps showing its own file. The closed split's buffer stays listed.
vim.keymap.set("n", "<leader>sa", function()
    local edit_wins = require("util.edit-windows").list()
    local left_win = edit_wins[1]
    local current_win = vim.api.nvim_get_current_win()
    if #edit_wins <= 1 or current_win == left_win then
        return
    end
    vim.api.nvim_win_close(current_win, false)
    vim.api.nvim_set_current_win(left_win)
end, { desc = "Close split, keep its buffer, focus left" })

-- Copy the diagnostic under the cursor.
vim.keymap.set("n", "<leader>ce", function()
    local diagnostics = vim.diagnostic.get(0, { lnum = vim.fn.line(".") - 1 })
    if #diagnostics > 0 then
        local message = diagnostics[1].message
        vim.fn.setreg("+", message)
        print("Copied diagnostic: " .. message)
    else
        print("No diagnostic at cursor")
    end
end, { noremap = true, silent = true, desc = "Copy diagnostic to clipboard" })
