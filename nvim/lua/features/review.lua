-- The review that `lgtm` opens (zsh/lgtm.zsh): Diffview, and a look for new
-- commits behind it. \ru takes them, so the code never changes while you read.
local M = {}

-- What the last check found: "3 new commits", or nil.
local news
local busy = false

local function notify(msg, level)
    vim.notify("lgtm: " .. msg, level or vim.log.levels.INFO)
end

-- Run a function of zsh/lgtm.zsh in the review's folder, without a wait.
function M.zsh(args, on_done)
    vim.system(
        vim.list_extend({ "zsh", "-fc", 'source "$1"; shift; "$@"', "lgtm", vim.env.LGTM_SCRIPT }, args),
        { text = true, timeout = 60000 },
        vim.schedule_wrap(on_done)
    )
end

local function reason(result)
    local why = vim.split(vim.trim(result.stderr or ""), "\n")[1]
    return why ~= "" and why or "no answer"
end

local function describe(output)
    local parts = {}
    local commits = tonumber(output:match("commits (%d+)"))
    if commits then
        parts[1] = commits == 0 and "the branch was rewritten"
            or commits .. (commits == 1 and " new commit" or " new commits")
    end
    local base = output:match("base (%S+)")
    if base then
        parts[#parts + 1] = "the target is " .. base
    end
    return parts[1] and table.concat(parts, ", ") or nil
end

local function check(on_done)
    if busy then
        return
    end
    busy = true
    M.zsh({ "_lgtm_check" }, function(result)
        busy = false
        if result.code ~= 0 then
            notify("cannot look for new commits: " .. reason(result), vim.log.levels.WARN)
            return
        end
        news = describe(result.stdout)
        on_done()
    end)
end

-- The new view opens before the old one closes: with neither, tool-tab.lua quits.
local function reopen(base)
    local lib = require("diffview.lib")
    local old = lib.views[1]
    vim.env.LGTM_BASE = base
    vim.cmd.checktime()
    M.open(old and old.cur_entry and old.cur_entry.path)
    if old then
        old:close()
        lib.dispose_view(old)
    end
end

-- Diffview's own buffers count as modified too, so look at files only.
local function unsaved_file()
    return vim.iter(vim.fn.getbufinfo({ bufmodified = 1 })):any(function(info)
        return vim.bo[info.bufnr].buftype == ""
    end)
end

local function apply()
    if unsaved_file() then
        notify("save or undo your changes first", vim.log.levels.WARN)
        return
    end
    busy = true
    M.zsh({ "_lgtm_update" }, function(result)
        busy = false
        if result.code ~= 0 then
            notify("not updated: " .. reason(result), vim.log.levels.WARN)
            return
        end
        reopen(vim.trim(result.stdout))
        notify("updated, " .. news)
        news = nil
    end)
end

function M.update()
    if vim.env.LGTM_LOCAL == "1" then
        notify("this is a worktree of yours, not a review: nothing to update")
        return
    end
    if busy then
        notify("still looking for new commits")
    elseif news then
        apply()
    else
        check(function()
            if news then
                apply()
            else
                notify("up to date")
            end
        end)
    end
end

-- Diffview lists untracked files only against the index, so tell that some are
-- missing.
local function warn_untracked()
    vim.system(
        { "git", "ls-files", "--others", "--exclude-standard" },
        { text = true },
        vim.schedule_wrap(function(result)
            local count = select(2, (result.stdout or ""):gsub("\n", ""))
            if count > 0 then
                notify(count .. " untracked file(s) not in this diff, see git status", vim.log.levels.WARN)
            end
        end)
    )
end

-- base...HEAD: from where the branch split off, as a pull request shows it.
-- --imply-local: the right side is the real file, so LSP and edits work.
-- LGTM_LOCAL: a worktree that is not a review. LGTM_BASE is then the commit where
-- it split off, and the files on disk show uncommitted changes too.
function M.open(path)
    require("lazy").load({ plugins = { "diffview.nvim" } })
    local args = vim.env.LGTM_LOCAL == "1" and { vim.env.LGTM_BASE }
        or { vim.env.LGTM_BASE .. "...HEAD", "--imply-local" }
    if path then
        args[#args + 1] = "--selected-file=" .. path
    end
    vim.cmd.DiffviewOpen({ args = args })
    vim.keymap.set("n", "<leader>ru", M.update, { desc = "Update the review" })

    if vim.env.LGTM_LOCAL == "1" then
        warn_untracked()
    end
    if vim.env.LGTM_PR then
        require("features.pr-comments").start()
    end
    if vim.env.LGTM_CHECK then
        vim.env.LGTM_CHECK = nil
        check(function()
            if news then
                notify(news .. ". \\ru updates the review")
            end
        end)
    end
end

return M
