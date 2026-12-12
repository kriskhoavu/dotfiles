-- Uppercase searches drop ignore rules. This list cuts 35k files to 1.9k.
local EXCLUDE = {
    ".git",
    "node_modules",
    ".venv",
    "venv",
    "__pycache__",
    "dist",
    "build",
    "target",
    ".gradle",
    "vendor",
    ".next",
    ".turbo",
    "coverage",
    ".terraform",
    ".mypy_cache",
    ".pytest_cache",
}

local function rg_excludes()
    local out = {}
    for _, dir in ipairs(EXCLUDE) do
        out[#out + 1] = ("-g '!%s'"):format(dir)
    end
    return table.concat(out, " ")
end

-- Parallel rg + sort(1) beats rg --sort=path (3x slower). -s keeps line order.
local SORT_FILES = "LC_ALL=C sort"
local SORT_GREP = "LC_ALL=C sort -t: -k1,1 -s"

-- fzf-lua inserts --hidden after the first word, so the pipe survives.
local function sorted_files(rg_opts)
    return { cmd = ("rg %s | %s"):format(rg_opts, SORT_FILES) }
end

local function neotree_directory()
    if vim.b.neo_tree_source ~= "filesystem" then
        return nil
    end
    local node = require("util.neo-tree-node").node()
    return node and node.type == "directory" and node.path or nil
end

local function with_neotree_directory(opts)
    local directory = neotree_directory()
    if not directory then
        return opts or {}
    end

    return vim.tbl_extend("force", opts or {}, { cwd = directory })
end

local function leave_neo_tree()
    if vim.bo.filetype == "neo-tree" then
        require("util.edit-windows").focus()
    end
end

return {
    "ibhagwan/fzf-lua",
    keys = {
        {
            "<leader>ff",
            function()
                local opts = with_neotree_directory(sorted_files([[--color=never --files -g "!.git" -g "!.jj"]]))
                leave_neo_tree()
                require("fzf-lua").files(opts)
            end,
            desc = "Find Files",
        },
        {
            "<leader>fF",
            function()
                local opts =
                    with_neotree_directory(sorted_files("--color=never --files --hidden --no-ignore " .. rg_excludes()))
                leave_neo_tree()
                require("fzf-lua").files(opts)
            end,
            desc = "Find Files everywhere (ignore rules off)",
        },
        {
            "<leader>ft",
            function()
                local opts = with_neotree_directory()
                leave_neo_tree()
                require("fzf-lua").live_grep(opts)
            end,
            desc = "Live Grep",
        },
        {
            "<leader>fg",
            function()
                local opts = with_neotree_directory()
                leave_neo_tree()
                require("fzf-lua").git_files(opts)
            end,
            desc = "Find Git Files",
        },
        {
            "<leader>fT",
            function()
                local opts = with_neotree_directory({
                    rg_opts = "--column --line-number --no-heading --color=always --smart-case --hidden --no-ignore "
                        .. rg_excludes()
                        .. " -e",
                })
                leave_neo_tree()
                require("fzf-lua").live_grep(opts)
            end,
            desc = "Live Grep everywhere (ignore rules off)",
        },
        {
            "<leader>fb",
            function()
                leave_neo_tree()
                require("fzf-lua").buffers()
            end,
            desc = "Buffers",
        },
        {
            "<leader>fh",
            function()
                leave_neo_tree()
                require("fzf-lua").help_tags()
            end,
            desc = "Help Tags",
        },
        {
            "<leader>fs",
            function()
                local opts = with_neotree_directory({ search = vim.fn.input("Grep For > ") })
                leave_neo_tree()
                require("fzf-lua").grep(opts)
            end,
            desc = "FZF grep with input",
        },
    },
    config = function()
        require("fzf-lua").setup({
            winopts = {
                width = 0.90,
                height = 0.85,
                preview = { layout = "horizontal" },
                on_create = function(e)
                    -- No fallback to the current buffer: it would get the picker keymaps.
                    local buf = e and e.bufnr
                    if not buf or not vim.api.nvim_buf_is_valid(buf) then
                        return
                    end
                    require("ui.floats").keep_focus_inside(buf, "the fzf picker")
                    for _, key in ipairs({ "<C-h>", "<C-j>", "<C-k>" }) do
                        vim.keymap.set("t", key, key, {
                            buffer = buf,
                            silent = true,
                            desc = "Send " .. key .. " to fzf",
                        })
                    end
                    -- Ctrl-C, not fzf-lua's esc: its callback nvim can fail and strand the picker.
                    local function close_picker()
                        local chan = vim.bo[buf].channel
                        if chan and chan > 0 then
                            vim.api.nvim_chan_send(chan, string.char(3))
                        end
                    end
                    vim.keymap.set("t", "<Esc>", close_picker, {
                        buffer = buf,
                        silent = true,
                        desc = "Close the picker",
                    })

                    -- Global maps, set once: preview rebuilds make buffer-local maps miss.
                    if not _G.__fzf_modal_keys then
                        _G.__fzf_modal_keys = true

                        -- A hidden picker stays in __SELF for resume. Only one on screen counts.
                        local function visible_picker()
                            local ok, win = pcall(function()
                                return require("fzf-lua.win").__SELF()
                            end)
                            if ok and win and win.fzf_winid and vim.api.nvim_win_is_valid(win.fzf_winid) then
                                return win
                            end
                        end

                        local function send_to_fzf(byte)
                            local win = visible_picker()
                            local chan = win and win.fzf_bufnr and vim.bo[win.fzf_bufnr].channel
                            if chan and chan > 0 then
                                vim.api.nvim_chan_send(chan, string.char(byte))
                            end
                        end

                        local function focus_list()
                            local win = visible_picker()
                            if win and win.fzf_winid and vim.api.nvim_win_is_valid(win.fzf_winid) then
                                vim.api.nvim_set_current_win(win.fzf_winid)
                                vim.cmd.startinsert()
                            end
                        end

                        local inside = {
                            ["<C-h>"] = focus_list,
                            ["<C-j>"] = function()
                                send_to_fzf(0x0e)
                            end,
                            ["<C-k>"] = function()
                                send_to_fzf(0x10)
                            end,
                            ["<C-l>"] = function() end,
                            ["<Esc>"] = function()
                                focus_list()
                                send_to_fzf(0x03)
                            end,
                        }

                        -- maparg returns buffer-local maps.
                        local function global_normal_map(lhs)
                            local want = vim.api.nvim_replace_termcodes(lhs, true, true, true)
                            for _, m in ipairs(vim.api.nvim_get_keymap("n")) do
                                if vim.api.nvim_replace_termcodes(m.lhs, true, true, true) == want then
                                    return m
                                end
                            end
                        end

                        for key, fn in pairs(inside) do
                            local prev = global_normal_map(key)
                            vim.keymap.set("n", key, function()
                                if visible_picker() then
                                    fn()
                                elseif prev and prev.callback then
                                    prev.callback()
                                elseif prev and prev.rhs then
                                    vim.api.nvim_feedkeys(
                                        vim.api.nvim_replace_termcodes(prev.rhs, true, true, true),
                                        prev.noremap == 1 and "n" or "m",
                                        false
                                    )
                                end
                            end, { silent = true, desc = "Stay inside the fzf picker" })
                        end
                    end

                    vim.keymap.set("t", "<C-l>", function()
                        local ok, win = pcall(function()
                            return require("fzf-lua.win").__SELF()
                        end)
                        if ok and win and win.preview_winid and vim.api.nvim_win_is_valid(win.preview_winid) then
                            vim.api.nvim_set_current_win(win.preview_winid)
                        end
                    end, { buffer = buf, silent = true, desc = "Focus the preview" })
                end,
            },
            -- Keep the sorted order on equal scores.
            files = { fzf_opts = { ["--tiebreak"] = "pathname,index" } },
            -- Icons or rg_glob pipe each line through Lua. Off: 1.2s -> 0.3s.
            grep = { filter = SORT_GREP, file_icons = false, rg_glob = false },
            lsp = {
                -- A timeout blocks until every server answers.
                async_or_timeout = true,
            },
            fzf_colors = { true, bg = "-1", gutter = "-1" },
            keymap = { fzf = { ["ctrl-q"] = "select-all+accept" } },
        })
    end,
}
