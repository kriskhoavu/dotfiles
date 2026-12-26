return {
    {
        "nvim-neo-tree/neo-tree.nvim",
        branch = "v3.x",
        dependencies = {
            "MunifTanjim/nui.nvim",
            "nvim-lua/plenary.nvim",
            "nvim-tree/nvim-web-devicons",
        },
        cmd = "Neotree",
        keys = {
            { "<leader>1", "<cmd>Neotree toggle left<cr>", silent = true, desc = "Toggle Explorer" },
            { "<leader>f.", "<cmd>Neotree filesystem reveal left<cr>", silent = true, desc = "Select in Project View" },
            { "<leader>gs", "<cmd>Neotree toggle git_status left<cr>", silent = true, desc = "Toggle Git status tree" },
        },
        -- Load early only when it opens at start. `nvim file` skips its ~60ms.
        -- So does a tool tab: the tool covers the tree, and the VimEnter
        -- autocmd below, which opens it, is only made when this loads.
        init = function()
            local arg = vim.fn.argv(0)
            if vim.env.NVIM_TOOL_TAB then
                return
            end
            if vim.fn.argc() == 0 or vim.fn.isdirectory(arg) == 1 then
                require("lazy").load({ plugins = { "neo-tree.nvim" } })
            end
        end,
        config = function()
            local fs_commands = require("neo-tree.sources.filesystem.commands")
            local fs = require("neo-tree.sources.filesystem")
            local renderer = require("neo-tree.ui.renderer")

            local function drill_down(state)
                local node = state.tree:get_node()
                if not node then
                    return
                end

                if node.type ~= "directory" then
                    fs_commands.open(state)
                    return
                end

                local function drill(current)
                    if not current then
                        return
                    end

                    if not current:is_expanded() then
                        -- toggle_directory renders only unloaded nodes. Expand loaded ones here.
                        if current.loaded == false then
                            fs.toggle_directory(state, current, nil, true, false, function()
                                vim.schedule(function()
                                    drill(state.tree:get_node(current:get_id()))
                                end)
                            end)
                            return
                        end
                        current:expand()
                        state.explicitly_opened_nodes = state.explicitly_opened_nodes or {}
                        state.explicitly_opened_nodes[current:get_id()] = true
                    end

                    local children = state.tree:get_nodes(current:get_id())
                    if not children or #children == 0 then
                        renderer.redraw(state)
                        return
                    end

                    -- Redraw once, not per level: a deep chain costs one repaint.
                    local first = children[1]
                    if #children == 1 and first.type == "directory" then
                        drill(first)
                        return
                    end
                    renderer.redraw(state)
                    renderer.focus_node(state, first:get_id())
                end

                drill(node)
            end

            local function copy_node_path(state, mode)
                local node = state.tree:get_node()
                if not node or not node.path then
                    return
                end

                local path = node.path
                if mode == "relative" then
                    path = vim.fn.fnamemodify(path, ":.")
                end

                vim.fn.setreg("+", path)
                vim.fn.setreg('"', path)
                vim.notify("Copied path: " .. path)
            end

            require("neo-tree").setup({
                open_files_do_not_replace_types = { "trouble", "qf" },
                filesystem = {
                    use_libuv_file_watcher = true,
                    group_empty_dirs = false,
                    follow_current_file = { enabled = false },
                    filtered_items = {
                        -- hide_* only dims entries. Only gitignored ones are dimmed.
                        visible = true,
                        hide_dotfiles = false,
                        hide_gitignored = true,
                    },
                    components = {
                        name = function(config, node, state)
                            local highlights = require("neo-tree.ui.highlights")
                            local common = require("neo-tree.sources.common.components")
                            local highlight = config.highlight or highlights.FILE_NAME
                            if node.type == "directory" then
                                highlight = highlights.DIRECTORY_NAME
                            end
                            if node:get_depth() == 1 then
                                return {
                                    text = vim.fn.fnamemodify(node.path, ":t"),
                                    highlight = highlight,
                                }
                            end

                            -- This override drops the default dimming, so reapply it.
                            if config.use_filtered_colors ~= false then
                                local filtered_by = common.filtered_by(config, node, state)
                                highlight = filtered_by.highlight or highlight
                            end

                            return {
                                text = node.name,
                                highlight = highlight,
                            }
                        end,
                    },
                    find_by_full_path_words = false,
                    find_command = "find",
                    find_args = {
                        fd = {
                            "--exclude",
                            ".git",
                            "--exclude",
                            "node_modules",
                        },
                    },
                    async_directory_scan = "auto",
                    window = {
                        mappings = {
                            ["<cr>"] = drill_down,
                            ["l"] = drill_down,
                            ["h"] = "close_node",
                            ["/"] = "fuzzy_finder",
                            ["gf"] = function(state)
                                local node = state.tree:get_node()
                                local path = node.type == "directory" and node.path
                                    or vim.fn.fnamemodify(node.path, ":h")
                                vim.fn.jobstart({ "open", path }, { detach = true })
                            end,
                            ["y"] = function(state)
                                copy_node_path(state, "relative")
                            end,
                            ["Y"] = function(state)
                                copy_node_path(state, "absolute")
                            end,
                        },
                    },
                },
                git_status = {
                    window = {
                        mappings = {
                            -- Lua API: the command exists only once loaded. Spaces stay intact.
                            ["gd"] = function(state)
                                local node = state.tree:get_node()
                                if not node or not node.path or node.type == "directory" then
                                    return
                                end
                                require("diffview").open({ "--", node.path })
                            end,
                        },
                    },
                },
            })

            local neotree_win_id = nil
            local neotree_buf_id = nil

            _G.NeoTreeStatusline = function()
                local ok, state = pcall(function()
                    return require("neo-tree.sources.manager").get_state(vim.b.neo_tree_source or "filesystem")
                end)
                local root = ok and state.path or vim.fn.getcwd()
                -- The tree window is gone while \1 closes it, so get_node can fail.
                local found, node = false, nil
                if ok and state.tree then
                    found, node = pcall(state.tree.get_node, state.tree)
                end
                local selected = found and node and node.name or ""
                local function escape_statusline(text)
                    return (text:gsub("%%", "%%%%"))
                end
                return " "
                    .. escape_statusline(vim.fn.fnamemodify(root, ":t"))
                    .. "%="
                    .. escape_statusline(selected)
                    .. " "
            end
            local neotree_statusline = "%{%v:lua.NeoTreeStatusline()%}"

            vim.api.nvim_create_autocmd("FileType", {
                pattern = "neo-tree",
                callback = function()
                    vim.wo.statusline = neotree_statusline
                end,
            })
            vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
                callback = function()
                    if vim.bo.filetype == "neo-tree" then
                        vim.wo.statusline = neotree_statusline
                    end
                end,
            })

            vim.api.nvim_create_autocmd("FileType", {
                group = vim.api.nvim_create_augroup("NeoTreePin", { clear = true }),
                pattern = "neo-tree",
                callback = function()
                    neotree_win_id = vim.api.nvim_get_current_win()
                    neotree_buf_id = vim.api.nvim_get_current_buf()
                    vim.opt_local.winfixwidth = true
                end,
            })

            vim.api.nvim_create_autocmd("BufWinEnter", {
                group = vim.api.nvim_create_augroup("NeoTreeRedirect", { clear = true }),
                callback = function(args)
                    local buf = args.buf
                    if vim.bo[buf].buftype ~= "" or vim.bo[buf].filetype == "neo-tree" then
                        return
                    end
                    local win = vim.api.nvim_get_current_win()
                    if not neotree_win_id or win ~= neotree_win_id then
                        return
                    end

                    local target = vim.tbl_filter(function(w)
                        return w ~= neotree_win_id
                    end, require("util.edit-windows").list())[1]

                    if target then
                        vim.api.nvim_win_set_buf(target, buf)
                        vim.api.nvim_set_current_win(target)
                    else
                        -- Not "wincmd l | edit #": it throws E499 with no alternate file.
                        vim.cmd("rightbelow vsplit")
                        vim.api.nvim_win_set_buf(0, buf)
                        if
                            neotree_buf_id
                            and vim.api.nvim_buf_is_valid(neotree_buf_id)
                            and vim.api.nvim_win_is_valid(neotree_win_id)
                        then
                            vim.api.nvim_win_set_buf(neotree_win_id, neotree_buf_id)
                        end
                    end
                end,
            })

            vim.api.nvim_create_autocmd("VimEnter", {
                nested = true,
                callback = vim.schedule_wrap(function()
                    if vim.fn.argc() ~= 0 then
                        return
                    end
                    vim.cmd("Neotree filesystem reveal left")
                    vim.cmd("wincmd l")

                    -- Restored terminals come back unloaded with buftype "", so match the name.
                    local dead = {}
                    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                        if
                            vim.api.nvim_buf_is_valid(buf)
                            and vim.api.nvim_buf_get_name(buf):match("^term://")
                            and not (vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal")
                        then
                            dead[#dead + 1] = buf
                        end
                    end
                    for _, buf in ipairs(dead) do
                        pcall(vim.api.nvim_buf_delete, buf, { force = true })
                    end
                end),
            })
        end,
    },
}
