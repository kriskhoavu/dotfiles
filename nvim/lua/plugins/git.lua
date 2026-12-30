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

-- As Bitbucket shows it: the old version is red, the new one is green. Vim has
-- one colour for a changed line on both sides.
local function set_diff_highlights()
    local c = require("ui.theme-mode").colors
    vim.api.nvim_set_hl(0, "ReviewOldLine", { bg = c.diff_remove })
    vim.api.nvim_set_hl(0, "ReviewOldWord", { bg = c.diff_remove_word })
    vim.api.nvim_set_hl(0, "ReviewNewLine", { bg = c.diff_add })
    vim.api.nvim_set_hl(0, "ReviewNewWord", { bg = c.diff_add_word })
    vim.api.nvim_set_hl(0, "ReviewFiller", { fg = c.diff_filler })
end

local function diff_winhl(side)
    return {
        "DiffAdd:Review" .. side .. "Line",
        "DiffChange:Review" .. side .. "Line",
        "DiffText:Review" .. side .. "Word",
        "DiffTextAdd:Review" .. side .. "Word",
        "DiffDelete:ReviewFiller",
    }
end

local function file_panel_keys()
    local keys = close_keys()
    table.insert(keys, {
        "n",
        "<space>",
        function()
            require("diffview.actions").select_entry()
        end,
        { desc = "Open the diff and stay in the list, or fold the directory" },
    })
    -- Diffview's own Enter and `o` show the diff but stay in the list.
    table.insert(keys, {
        "n",
        "l",
        function()
            require("diffview.actions").focus_entry()
        end,
        { desc = "Open the diff and go into it, or fold the directory" },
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
            set_diff_highlights()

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
            hooks = {
                view_post_layout = function(view)
                    view.winopts.diff2.a.winhl = diff_winhl("Old")
                    view.winopts.diff2.b.winhl = diff_winhl("New")
                end,
            },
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
                        require("features.review").open()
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
