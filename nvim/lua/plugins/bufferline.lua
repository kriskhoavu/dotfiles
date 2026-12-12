return {
    {
        "akinsho/bufferline.nvim",
        version = "*",
        event = "VeryLazy",
        dependencies = { "nvim-tree/nvim-web-devicons", "nvim-mini/mini.bufremove" },
        config = function()
            local mode = require("ui.theme-mode")
            local c = mode.colors
            local selected_background = mode.selected_bg

            -- :bdelete closes the window too, which can leave Neo-tree alone.
            local function close_buffer_keep_layout(bufnr)
                bufnr = bufnr or vim.api.nvim_get_current_buf()
                if not vim.api.nvim_buf_is_valid(bufnr) then
                    return
                end
                require("mini.bufremove").delete(bufnr, vim.bo[bufnr].buftype == "terminal")
            end

            require("bufferline").setup({
                highlights = {
                    fill = { bg = c.fill_bg },
                    background = { fg = c.tab_fg, bg = c.tab_bg },
                    buffer_visible = { fg = c.visible_fg, bg = c.visible_bg },
                    buffer_selected = { fg = "#ffffff", bg = selected_background, bold = true, italic = false },
                    indicator_selected = { fg = "#ffffff", bg = selected_background },
                    close_button_selected = { fg = "#ffffff", bg = selected_background },
                    modified_selected = { fg = "#f5a97f", bg = selected_background },
                    diagnostic_selected = { fg = "#ffffff", bg = selected_background },
                    hint_selected = { fg = "#94e2d5", bg = selected_background },
                    info_selected = { fg = "#89b4fa", bg = selected_background },
                    warning_selected = { fg = "#f9e2af", bg = selected_background },
                    error_selected = { fg = "#f38ba8", bg = selected_background },
                    -- Unset, these show the colorscheme's grey block inside the chip.
                    duplicate = { fg = c.tab_fg, bg = c.tab_bg, italic = false },
                    duplicate_visible = { fg = c.visible_fg, bg = c.visible_bg, italic = false },
                    duplicate_selected = { fg = "#ffffff", bg = selected_background, bold = true, italic = false },

                    -- Unset: grey box around the X.
                    close_button = { fg = c.close_fg, bg = c.tab_bg },
                    close_button_visible = { fg = c.close_fg, bg = c.visible_bg },
                    modified = { fg = c.tab_fg, bg = c.tab_bg },
                    modified_visible = { fg = c.visible_fg, bg = c.visible_bg },

                    separator = { fg = c.separator, bg = c.tab_bg },
                    separator_visible = { fg = c.separator, bg = c.visible_bg },
                    separator_selected = { fg = "#ffffff", bg = selected_background },
                },
                options = {
                    mode = "buffers",
                    numbers = "none",
                    close_command = close_buffer_keep_layout,
                    right_mouse_command = close_buffer_keep_layout,
                    diagnostics = false,
                    name_formatter = function(buf)
                        if vim.bo[buf.bufnr].buftype == "terminal" then
                            local path = buf.path or ""
                            local shell = path:match("/([^/]+)$") or "terminal"
                            local index = 0
                            for _, b in ipairs(vim.api.nvim_list_bufs()) do
                                if
                                    vim.api.nvim_buf_is_valid(b)
                                    and vim.bo[b].buflisted
                                    and vim.bo[b].buftype == "terminal"
                                then
                                    index = index + 1
                                    if b == buf.bufnr then
                                        return shell .. " - " .. index
                                    end
                                end
                            end
                            return shell
                        end
                    end,
                    offsets = {
                        {
                            filetype = "neo-tree",
                            text = "File Explorer",
                            highlight = "NeoTreeHeader",
                            separator = true,
                        },
                    },
                    show_buffer_close_icons = true,
                    show_close_icon = false,
                    separator_style = { "┃", "┃" },
                    custom_filter = function(buf_number)
                        local buf_name = vim.fn.bufname(buf_number)
                        local buf_type = vim.bo[buf_number].buftype
                        if buf_name:match("^gitsigns://") then
                            return false
                        end
                        if buf_name == "" and buf_type == "" then
                            return false
                        end
                        return true
                    end,
                },
            })

            vim.keymap.set({ "n", "i", "t" }, "<A-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer" })
            vim.keymap.set({ "n", "i", "t" }, "<A-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer" })

            -- No Alt+digit maps: tmux eats Alt+1..9 first.
            vim.keymap.set("n", "<leader>x", function()
                local current = vim.fn.bufnr("%")
                local buftype = vim.api.nvim_get_option_value("buftype", { buf = current })

                if vim.wo.diff then
                    local gitsigns_diff = require("features.gitsigns-diff")
                    if gitsigns_diff.is_open() then
                        gitsigns_diff.close()
                    else
                        vim.cmd("diffoff")
                    end
                    return
                end

                local editing_wins = require("util.edit-windows").list()

                if #editing_wins > 1 then
                    vim.cmd("wincmd c")
                    if #vim.fn.win_findbuf(current) == 0 then
                        if buftype == "terminal" then
                            vim.cmd("bdelete! " .. current)
                        else
                            pcall(vim.cmd, "bdelete " .. current)
                        end
                    end
                else
                    local bufs = vim.fn.getbufinfo({ buflisted = 1 })
                    if #bufs <= 1 then
                        vim.cmd("quit")
                    else
                        vim.cmd("bprevious")
                        if buftype == "terminal" then
                            vim.cmd("bdelete! " .. current)
                        else
                            vim.cmd("bdelete " .. current)
                        end
                    end
                end
            end, { desc = "Close current buffer, switch to previous" })
            vim.keymap.set("n", "<leader>X", function()
                local current = vim.api.nvim_get_current_buf()
                -- Test "listed", not "loaded": a restored session leaves buffers unloaded.
                for _, buf in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
                    local bufnr = buf.bufnr
                    if bufnr ~= current and vim.bo[bufnr].buftype == "" then
                        -- An unsaved buffer errors. pcall keeps the loop going.
                        pcall(vim.api.nvim_buf_delete, bufnr, { force = false })
                    end
                end
            end, { desc = "Close other buffers (keep terminals)" })
        end,
    },
}
