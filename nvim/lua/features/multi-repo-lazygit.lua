-- <leader>4: one lazygit tab per repo under a root, plus an overview tab.
-- Discovery must match tmux/scripts/tmux-org-tabs.sh.

local lazygit = require("features.lazygit-launcher")
local chips = require("ui.tab-chips")
local floats = require("ui.floats")

local M = {}

local state = {
    win = -1,
    root = nil,
    repos = {},
    bufs = {},
    overview = -1,
    current = 0,
    pinned = false,
    status = {},
}

local ns = vim.api.nvim_create_namespace("OrgGit")

local hide
local settle_terminal_view
local row_to_repo, repo_to_row = {}, {}

-- ui/floats.lua kills Alt-h/l unless given nav.
local nav = {
    prev = function()
        M.show_tab(state.current <= 0 and #state.repos or state.current - 1)
    end,
    next = function()
        M.show_tab(state.current >= #state.repos and 0 or state.current + 1)
    end,
    jump = function(n)
        M.show_tab(n)
    end,
}

local function set_highlights()
    local c = chips.colors()
    local hls = {
        -- Gold, not red: dirty is not an error.
        OrgGitChipDirty = { fg = c.gold, bg = c.name_bg, bold = true },
        OrgGitChipSync = { fg = c.teal, bg = c.name_bg, bold = true },

        OrgGitRepo = { fg = c.blue, bold = true },
        OrgGitBranch = { fg = c.overlay_1 },
        OrgGitClean = { fg = c.overlay_1 },
        OrgGitDirty = { fg = c.gold },
        OrgGitSync = { fg = c.teal },
        OrgGitSubject = { fg = c.overlay_1, italic = true },
        OrgGitHeader = { fg = c.text, bold = true },
        OrgGitHeaderDim = { fg = c.overlay_1 },
        OrgGitColumns = { fg = c.teal },
        OrgGitIndex = { fg = c.mauve },
        OrgGitFooter = { fg = c.overlay_1 },
        OrgGitRule = { fg = c.surface_1 },
    }
    for name, val in pairs(hls) do
        vim.api.nvim_set_hl(0, name, val)
    end
end

set_highlights()
vim.api.nvim_create_autocmd("ColorScheme", { callback = set_highlights, desc = "Org git highlights" })

-- include_root is off for find_org_root, else every repo is an org.
local function find_repos(root, include_root)
    local repos = {}
    for name, kind in vim.fs.dir(root) do
        -- Symlinked repos report as "link".
        if kind == "directory" or kind == "link" then
            local path = vim.fs.joinpath(root, name)
            if vim.uv.fs_stat(vim.fs.joinpath(path, ".git")) then
                repos[#repos + 1] = { name = name, path = path }
            end
        end
    end
    table.sort(repos, function(a, b)
        return a.name < b.name
    end)
    if include_root and vim.uv.fs_stat(vim.fs.joinpath(root, ".git")) then
        table.insert(repos, 1, { name = vim.fs.basename(root), path = root })
    end
    return repos
end

-- Check cwd first: a root can itself be a repo.
local function find_org_root()
    local cwd = vim.uv.cwd()
    if #find_repos(cwd) > 0 then
        return cwd
    end
    local found = vim.fs.find(".git", { path = cwd, upward = true, limit = 1 })[1]
    if found then
        local root = vim.fs.dirname(vim.fs.dirname(found))
        if #find_repos(root) > 0 then
            return root
        end
    end
    return cwd
end

local function parse_status(out)
    local info = { branch = "?", dirty = 0, ahead = 0, behind = 0 }
    for line in vim.gsplit(out, "\n", { trimempty = true }) do
        local head = line:match("^# branch%.head (.+)$")
        local ab_a, ab_b = line:match("^# branch%.ab %+(%d+) %-(%d+)$")
        if head then
            info.branch = head
        elseif ab_a then
            info.ahead, info.behind = tonumber(ab_a), tonumber(ab_b)
        elseif line:match("^[12u?] ") then
            info.dirty = info.dirty + 1
        end
    end
    return info
end

local function refresh_status(done)
    if #state.repos == 0 then
        if done then
            done()
        end
        return
    end

    local pending = #state.repos * 2

    local function finish()
        pending = pending - 1
        if pending > 0 then
            return
        end
        if done then
            vim.schedule(done)
        end
    end

    for _, repo in ipairs(state.repos) do
        state.status[repo.path] = state.status[repo.path] or {}

        -- Never fight a build or lazygit for the index lock.
        vim.system(
            { "git", "--no-optional-locks", "-C", repo.path, "status", "--porcelain=v2", "--branch" },
            { text = true },
            function(res)
                if res.code == 0 then
                    local info = parse_status(res.stdout)
                    local prev = state.status[repo.path] or {}
                    info.subject = prev.subject
                    state.status[repo.path] = info
                end
                finish()
            end
        )

        vim.system({ "git", "-C", repo.path, "log", "-1", "--pretty=%s" }, { text = true }, function(res)
            local entry = state.status[repo.path] or {}
            entry.subject = res.code == 0 and vim.trim(res.stdout) or ""
            state.status[repo.path] = entry
            finish()
        end)
    end
end

local function status_badge(info)
    if not info then
        return ""
    end
    local out = ""
    local function add(hl, text)
        out = out .. "%#" .. hl .. "#" .. text .. "%#TmuxChip#"
    end
    if (info.dirty or 0) > 0 then
        add("OrgGitChipDirty", "  \u{25cf} " .. info.dirty)
    end
    if (info.ahead or 0) > 0 then
        add("OrgGitChipSync", "  \u{2191} " .. info.ahead)
    end
    if (info.behind or 0) > 0 then
        add("OrgGitChipSync", "  \u{2193} " .. info.behind)
    end
    return out
end

-- Tabline in the winbar: lazygit owns every other row.
local function render_tabline()
    if not vim.api.nvim_win_is_valid(state.win) then
        return
    end

    local tabs = { { label = "overview" } }
    for _, repo in ipairs(state.repos) do
        tabs[#tabs + 1] = { label = repo.name, suffix = status_badge(state.status[repo.path]) }
    end

    state.close_x = state.close_x
        or floats.close_segment(
            function()
                return state.win
            end,
            nil,
            {
                -- Hide keeps lazygit alive.
                on_close = function()
                    hide()
                end,
            }
        )

    vim.wo[state.win].winbar = chips.render_tabs(tabs, state.current + 1, 0, "OrgGitTabClick") .. state.close_x
end

-- Not %-Ns: it pads by bytes.
local function pad_right(text, width)
    local fill = width - vim.fn.strdisplaywidth(text)
    return text .. string.rep(" ", math.max(0, fill))
end

local function truncate(text, width)
    if vim.fn.strdisplaywidth(text) <= width then
        return text
    end
    return vim.fn.strcharpart(text, 0, math.max(1, width - 1)) .. "\u{2026}"
end

local function render_overview()
    if not vim.api.nvim_buf_is_valid(state.overview) then
        return
    end

    local width = 0
    for _, repo in ipairs(state.repos) do
        width = math.max(width, vim.fn.strdisplaywidth(repo.name))
    end
    width = math.max(width, 4) + 2

    local branch_w = 0
    for _, repo in ipairs(state.repos) do
        local info = state.status[repo.path] or {}
        branch_w = math.max(branch_w, vim.fn.strdisplaywidth(info.branch or "?"))
    end
    branch_w = math.min(math.max(branch_w + 2, 14), 32)

    local total_dirty, total_ahead, repos_dirty = 0, 0, 0
    for _, repo in ipairs(state.repos) do
        local info = state.status[repo.path] or {}
        total_dirty = total_dirty + (info.dirty or 0)
        total_ahead = total_ahead + (info.ahead or 0)
        if (info.dirty or 0) > 0 then
            repos_dirty = repos_dirty + 1
        end
    end

    local header = "  " .. vim.fs.basename(state.root)
    local summary = ("   \u{00b7}   %d repos"):format(#state.repos)
    if total_dirty > 0 then
        summary = summary .. ("   \u{25cf} %d in %d"):format(total_dirty, repos_dirty)
    end
    if total_ahead > 0 then
        summary = summary .. ("   \u{2191} %d to push"):format(total_ahead)
    end
    if total_dirty == 0 and total_ahead == 0 then
        summary = summary .. "   all clean"
    end

    local columns = "  "
        .. pad_right("", 4)
        .. pad_right("repo", width)
        .. pad_right("branch", branch_w)
        .. pad_right("status", 9)
        .. pad_right("sync", 7)
        .. "last commit"
    local rule = "  " .. string.rep("\u{2500}", math.max(20, vim.fn.strdisplaywidth(columns) - 2))

    local lines = { "", header .. summary, "", columns, rule }
    local marks = {}
    row_to_repo, repo_to_row = {}, {}

    local function mark(row, col, len, hl)
        marks[#marks + 1] = { row, col, len, hl }
    end

    mark(1, 0, #header, "OrgGitHeader")
    mark(1, #header, #summary, "OrgGitHeaderDim")
    mark(3, 0, #columns, "OrgGitColumns")
    mark(4, 0, #rule, "OrgGitRule")

    for i, repo in ipairs(state.repos) do
        local info = state.status[repo.path] or {}
        local dirty = (info.dirty or 0) > 0 and ("\u{25cf} " .. info.dirty) or "clean"
        local sync = ""
        if (info.ahead or 0) > 0 then
            sync = sync .. "\u{2191} " .. info.ahead
        end
        if (info.behind or 0) > 0 then
            sync = sync .. (sync ~= "" and " " or "") .. "\u{2193} " .. info.behind
        end

        local subject = info.subject
        if not subject or subject == "" then
            subject = "—"
        end

        -- Truncate: a wrapped subject breaks the row-to-repo map.
        local used = 2 + 4 + width + branch_w + 9 + 7
        local room = math.max(12, vim.api.nvim_win_get_width(state.win) - used - 2)
        if vim.fn.strdisplaywidth(subject) > room then
            subject = vim.fn.strcharpart(subject, 0, room - 1) .. "…"
        end

        local branch = truncate(info.branch or "?", branch_w - 2)
        local cells = {
            "  ",
            pad_right(tostring(i), 4),
            pad_right(repo.name, width),
            pad_right(branch, branch_w),
            pad_right(dirty, 9),
            pad_right(sync, 7),
            subject,
        }
        local line = table.concat(cells)
        lines[#lines + 1] = line
        row_to_repo[#lines] = i
        repo_to_row[i] = #lines

        -- Byte offsets, not cells.
        local row = #lines - 1
        local at = 0
        local offsets = {}
        for idx, cell in ipairs(cells) do
            offsets[idx] = at
            at = at + #cell
        end

        mark(row, offsets[2], #cells[2], "OrgGitIndex")
        mark(row, offsets[3], #repo.name, "OrgGitRepo")
        mark(row, offsets[4], #branch, "OrgGitBranch")
        mark(row, offsets[5], #dirty, (info.dirty or 0) > 0 and "OrgGitDirty" or "OrgGitClean")
        if sync ~= "" then
            mark(row, offsets[6], #sync, "OrgGitSync")
        end
        mark(row, offsets[7], #subject, "OrgGitSubject")
    end

    if #state.repos == 0 then
        lines = { "", header .. summary, "", "  no repos one level under this root" }
    end

    lines[#lines + 1] = ""
    local footer = "  \u{23ce} open    r refresh    q close        anywhere: C-M-0-9   M-h / M-l"
    lines[#lines + 1] = footer
    mark(#lines - 1, 0, #footer, "OrgGitFooter")

    vim.bo[state.overview].modifiable = true
    vim.api.nvim_buf_set_lines(state.overview, 0, -1, false, lines)
    vim.bo[state.overview].modifiable = false

    vim.api.nvim_buf_clear_namespace(state.overview, ns, 0, -1)
    for _, m in ipairs(marks) do
        pcall(vim.api.nvim_buf_set_extmark, state.overview, ns, m[1], m[2], {
            end_col = m[2] + m[3],
            hl_group = m[4],
        })
    end
end

function hide()
    if vim.api.nvim_win_is_valid(state.win) then
        pcall(vim.api.nvim_win_hide, state.win)
    end
    state.win = -1
end

function _G.OrgGitOpenFile(path, line)
    -- Defer: RPC arrives mid-keystroke.
    vim.schedule(function()
        hide()
        lazygit.open_file(path, line)
    end)
    return ""
end

local function get_overview_buf()
    if vim.api.nvim_buf_is_valid(state.overview) then
        return state.overview
    end

    local buf = vim.api.nvim_create_buf(false, true)
    state.overview = buf
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].filetype = "orggit"
    vim.bo[buf].buflisted = false

    local function repo_index_at_cursor()
        local row = vim.api.nvim_win_get_cursor(state.win)[1]
        return row_to_repo[row]
    end

    vim.keymap.set("n", "<CR>", function()
        local idx = repo_index_at_cursor()
        if idx then
            M.show_tab(idx)
        end
    end, { buffer = buf, silent = true, desc = "Org git: open repo tab" })
    vim.keymap.set("n", "r", function()
        refresh_status(function()
            render_overview()
            render_tabline()
        end)
    end, { buffer = buf, silent = true, desc = "Org git: refresh status" })
    vim.keymap.set("n", "q", hide, { buffer = buf, silent = true, desc = "Org git: close" })
    for i = 1, 9 do
        vim.keymap.set("n", tostring(i), function()
            M.show_tab(i)
        end, { buffer = buf, silent = true, desc = "Org git: tab " .. i })
    end
    return buf
end

local function get_repo_terminal(repo)
    local buf = state.bufs[repo.path]
    if buf and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" then
        return buf
    end

    buf = vim.api.nvim_create_buf(false, true)
    state.bufs[repo.path] = buf
    floats.show_buffer(state.win, buf, { label = "the org git float", nav = nav })

    -- Registered after core/terminal-keys.lua's autocmd, so the winbar returns.
    lazygit.start({
        cwd = repo.path,
        handler = "OrgGitOpenFile",
        on_enter = settle_terminal_view,
        on_exit = function()
            -- Wipe it, else the next visit shows "[Process exited 0]".
            vim.schedule(function()
                local dead = state.bufs[repo.path]
                state.bufs[repo.path] = nil
                if vim.api.nvim_buf_is_valid(dead) then
                    pcall(vim.api.nvim_buf_delete, dead, { force = true })
                end
                if vim.api.nvim_win_is_valid(state.win) then
                    M.show_tab(0)
                end
            end)
        end,
    })

    return buf
end

-- Any scrolloff shifts the full-window lazygit frame.
settle_terminal_view = function()
    if not vim.api.nvim_win_is_valid(state.win) then
        return
    end
    vim.fn.winrestview({ leftcol = 0, topline = 1 })
    render_tabline()
end

function _G.OrgGitTabClick(index)
    M.show_tab(index)
end

function M.show_tab(idx)
    if not vim.api.nvim_win_is_valid(state.win) then
        return
    end
    local previous = state.current
    idx = math.max(0, math.min(idx or 0, #state.repos))
    state.current = idx

    if idx == 0 then
        floats.show_buffer(state.win, get_overview_buf(), { cursorline = true, label = "the org git float", nav = nav })
        render_overview()
        render_tabline()
        vim.cmd.stopinsert()
        local row = repo_to_row[math.max(previous, 1)] or repo_to_row[1]
        if row then
            pcall(vim.api.nvim_win_set_cursor, state.win, { row, 0 })
        end
        return
    end

    local repo = state.repos[idx]
    if vim.fn.isdirectory(repo.path) == 0 then
        vim.notify(("org-git: %s no longer exists, press \\4 twice to rescan"):format(repo.path), vim.log.levels.WARN)
        return M.show_tab(0)
    end
    local buf = get_repo_terminal(repo)
    floats.show_buffer(state.win, buf, { cursorline = false, label = "the org git float", nav = nav })

    render_tabline()
    vim.cmd.startinsert()
    settle_terminal_view()

    refresh_status(function()
        render_tabline()
        if state.current == 0 then
            render_overview()
        end
    end)
end

function M.toggle(root)
    if vim.api.nvim_win_is_valid(state.win) then
        hide()
        return
    end

    local new_root = root and vim.fn.expand(root) or (state.pinned and state.root) or find_org_root()
    state.pinned = state.pinned or root ~= nil
    -- Rescan on every open: a repo removed or renamed since the last open
    -- would otherwise start lazygit in a missing directory (E475).
    local current_path = new_root == state.root and state.repos[state.current] and state.repos[state.current].path
    if new_root ~= state.root then
        state.root = new_root
        state.status = {}
    end
    state.repos = find_repos(new_root, true)
    state.current = 0
    for i, repo in ipairs(state.repos) do
        if repo.path == current_path then
            state.current = i
        end
    end

    if #state.repos == 0 then
        vim.notify(("org-git: no repos one level under %s"):format(new_root), vim.log.levels.WARN)
        return
    end

    local _
    _, state.win = floats.open({
        buf = get_overview_buf(),
        label = "the org git float",
        nav = nav,
    })

    M.show_tab(state.current)
    refresh_status(function()
        render_tabline()
        if state.current == 0 then
            render_overview()
        end
    end)
end

vim.keymap.set({ "n", "t" }, "<leader>4", function()
    M.toggle()
end, { desc = "Toggle org git (repo tabs)" })

vim.api.nvim_create_user_command("OrgGit", function(opts)
    if opts.args == "" then
        state.pinned = false
    end
    M.toggle(opts.args ~= "" and opts.args or nil)
end, { nargs = "?", complete = "dir", desc = "Org-wide git float" })

return M
