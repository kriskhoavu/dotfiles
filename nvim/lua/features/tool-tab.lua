-- A tmux window that runs one tool: \2 Diffview, \3 lazygit, \4 org git.
-- Ghostty's Ctrl+Cmd+<digit> starts nvim here with NVIM_TOOL_TAB=<digit>
-- (tmux/scripts/hub.sh). `lgtm` (zsh/review.zsh) starts it with "review" and
-- LGTM_BASE, for a branch's diff.
-- When the tool closes and no file was opened from it, nvim quits, so the
-- window closes too.
local M = {}

-- Back at the empty start screen: one tab, no float, and every file window
-- shows an unnamed, unchanged buffer. Sidebars (neo-tree) do not count.
-- Diffview leaves the diffed files loaded, so check what is shown.
local function only_empty_buffer()
    if #vim.api.nvim_list_tabpages() ~= 1 then
        return false
    end
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_get_config(win).relative ~= "" then
            return false
        end
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.bo[buf].buftype == "terminal" then
            return false
        end
        if vim.bo[buf].buftype == "" and (vim.api.nvim_buf_get_name(buf) ~= "" or vim.bo[buf].modified) then
            return false
        end
    end
    return true
end

-- base...HEAD: from where the branch split off, as a pull request shows it.
-- --imply-local: the right side is the real file, so LSP and edits work.
function M.open_review()
    require("lazy").load({ plugins = { "diffview.nvim" } })
    vim.cmd.DiffviewOpen({ args = { vim.env.LGTM_BASE .. "...HEAD", "--imply-local" } })
end

function M.start(tool)
    vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function()
            vim.schedule(function()
                if tool == "review" then
                    M.open_review()
                else
                    vim.api.nvim_feedkeys(vim.keycode("<leader>" .. tool), "m", false)
                end
                -- Watch only after the tool is up, else the empty start quits.
                -- Diffview is up as soon as its command returns.
                vim.defer_fn(function()
                    vim.api.nvim_create_autocmd({ "WinClosed", "TabClosed" }, {
                        callback = function()
                            vim.schedule(function()
                                -- pcall: a changed buffer that is hidden stops qall with E37.
                                if only_empty_buffer() then
                                    pcall(vim.cmd, "qall")
                                end
                            end)
                        end,
                        desc = "Tool tab: quit when the tool closes",
                    })
                end, tool == "review" and 0 or 500)
            end)
        end,
    })
end

return M
