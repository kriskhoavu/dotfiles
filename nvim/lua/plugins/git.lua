local gitsigns_diff = require("features.gitsigns-diff")

local function close_diffview()
    vim.cmd("DiffviewClose")
end

local function close_keys()
    return {
        { "n", "q", close_diffview, { desc = "Close Diffview" } },
        { "n", "<esc>", close_diffview, { desc = "Close Diffview" } },
    }
end

-- Skip directory lines: showing them folds, as Enter does.
local function move_and_show_diff(key)
    return function()
        vim.cmd("normal! " .. vim.v.count1 .. key)
        local view = require("diffview.lib").get_current_view()
        local item = view and view.panel and view.panel:get_item_at_cursor()
        if item and type(item.collapsed) ~= "boolean" and item ~= view.cur_entry then
            view:set_file(item, false)
        end
    end
end

local function file_panel_keys()
    local keys = close_keys()
    table.insert(keys, { "n", "j", move_and_show_diff("j"), { desc = "Next line, show its diff" } })
    table.insert(keys, { "n", "k", move_and_show_diff("k"), { desc = "Previous line, show its diff" } })
    -- j/k show the diff already, so Enter goes into it.
    table.insert(keys, {
        "n",
        "<cr>",
        function()
            require("diffview.actions").focus_entry()
        end,
        { desc = "Go into the diff, or fold the directory" },
    })
    return keys
end

return {
    {
        "lewis6991/gitsigns.nvim",
        event = { "BufReadPre", "BufNewFile" },
        opts = {
            -- Off: blame per buffer and per save is slow on long histories.
            current_line_blame = false,
            current_line_blame_opts = {
                virt_text = true,
                virt_text_pos = "eol",
                -- No flicker on held j/k.
                delay = 300,
                ignore_whitespace = false,
            },
            current_line_blame_formatter = "  <author>, <author_time:%R> - <summary>",

            on_attach = function(bufnr)
                -- false skips attach.
                if vim.b[bufnr].bigfile then
                    return false
                end
                local gs = package.loaded.gitsigns
                local function map(mode, l, r, desc)
                    vim.keymap.set(mode, l, r, { buffer = bufnr, desc = desc })
                end

                map("n", "]h", function()
                    gs.nav_hunk("next")
                end, "Next hunk")
                map("n", "[h", function()
                    gs.nav_hunk("prev")
                end, "Prev hunk")

                map("n", "<leader>hs", gs.stage_hunk, "Stage hunk")
                map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")

                map("v", "<leader>hs", function()
                    gs.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
                end, "Stage hunk (visual)")
                map("v", "<leader>hr", function()
                    gs.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
                end, "Reset hunk (visual)")

                map("n", "<leader>hS", gs.stage_buffer, "Stage buffer")
                map("n", "<leader>hR", gs.reset_buffer, "Reset buffer")
                map("n", "<leader>hu", gs.undo_stage_hunk, "Undo stage hunk")

                map("n", "<leader>hb", function()
                    gs.blame_line({ full = true })
                end, "Blame line (full)")
                map("n", "<leader>hB", gs.toggle_current_line_blame, "Toggle line blame")

                map("n", "<leader>hp", gs.preview_hunk, "Preview hunk")
                -- Every changed file in one scrollable buffer: unstaged, then staged.
                map("n", "<leader>hP", "<cmd>Gitsigns diff --patch<CR>", "Patch view: all changes")
                map("n", "<leader>hd", function()
                    gitsigns_diff.toggle()
                end, "Toggle diff this")
                map("n", "<leader>hD", function()
                    gitsigns_diff.toggle("~")
                end, "Toggle diff this ~ (against last commit)")
                map({ "o", "x" }, "ih", ":<C-U>Gitsigns select_hunk<CR>", "Select hunk")
            end,
        },
    },
    {
        "sindrets/diffview.nvim",
        config = function(_, opts)
            require("diffview").setup(opts)

            -- The left pane has no path, so LSPs flood it. Mute until close.
            local diagnostics_were_enabled = true
            vim.api.nvim_create_autocmd("User", {
                group = vim.api.nvim_create_augroup("DiffviewQuietDiagnostics", { clear = true }),
                pattern = { "DiffviewViewOpened", "DiffviewViewClosed" },
                callback = function(args)
                    if args.match == "DiffviewViewOpened" then
                        diagnostics_were_enabled = vim.diagnostic.is_enabled()
                        vim.diagnostic.enable(false)
                    elseif diagnostics_were_enabled then
                        vim.diagnostic.enable(true)
                    end
                end,
            })
        end,
        opts = {
            keymaps = {
                view = close_keys(),
                file_panel = file_panel_keys(),
                file_history_panel = close_keys(),
            },
        },
        keys = {
            {
                "<leader>2",
                function()
                    local lib = require("diffview.lib")
                    local view = lib.views[1]
                    if lib.get_current_view() then
                        vim.cmd("DiffviewClose")
                    elseif view and vim.api.nvim_tabpage_is_valid(view.tabpage) then
                        -- Back from a file that gf opened.
                        vim.api.nvim_set_current_tabpage(view.tabpage)
                    elseif vim.env.LGTM_BASE then
                        require("features.tool-tab").open_review()
                    else
                        vim.cmd("DiffviewOpen")
                    end
                end,
                desc = "Toggle Diffview, or go back to it",
            },
            {
                "<leader>hf",
                function()
                    vim.cmd("DiffviewFileHistory %")
                end,
                desc = "File history",
            },
            {
                "<leader><Down>",
                function()
                    local lib = require("diffview.lib")
                    local view = lib.get_current_view()
                    if view and view.cur_entry then
                        local path = view.cur_entry.absolute_path
                        vim.cmd("DiffviewClose")
                        vim.cmd("edit " .. vim.fn.fnameescape(path))
                    end
                end,
                desc = "Open current file from Diffview (leader+Down)",
            },
        },
    },
}
