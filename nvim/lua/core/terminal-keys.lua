-- Esc and leader keys in :terminal buffers.

-- These apps read Esc and \ themselves, so those keys go to them.
local FULLSCREEN_APPS = {
    vi = true,
    vim = true,
    nvim = true,
    view = true,
    less = true,
    man = true,
    lazygit = true,
    fzf = true,
    htop = true,
    btop = true,
    top = true,
    k9s = true,
    claude = true,
    codex = true,
    copilot = true,
}

local function ps_finds_fullscreen_app(pty)
    local ps = vim.system({ "ps", "-o", "stat=,comm=", "-t", (pty:gsub("^/dev/", "")) }, { text = true }):wait()
    for line in (ps.stdout or ""):gmatch("[^\n]+") do
        local stat, comm = line:match("^%s*(%S+)%s+(.+)$")
        if stat and stat:find("+", 1, true) and FULLSCREEN_APPS[vim.fs.basename(comm)] then
            return true
        end
    end
    return false
end

-- macOS: read the tty's foreground process group in-process (about 0.05 ms, no ps spawn).
local read_proc_info
if jit.os == "OSX" then
    local ffi = require("ffi")
    ffi.cdef([[
        typedef struct {
            uint32_t pbi_flags, pbi_status, pbi_xstatus, pbi_pid, pbi_ppid;
            uint32_t pbi_uid, pbi_gid, pbi_ruid, pbi_rgid, pbi_svuid, pbi_svgid, rfu_1;
            char pbi_comm[16];
            char pbi_name[32];
            uint32_t pbi_nfiles, pbi_pgid, pbi_pjobc, e_tdev, e_tpgid;
            int32_t pbi_nice;
            uint64_t pbi_start_tvsec, pbi_start_tvusec;
        } proc_bsdinfo;
        int proc_pidinfo(int pid, int flavor, uint64_t arg, void *buffer, int buffersize);
    ]])
    local PROC_PIDTBSDINFO = 3
    local info = ffi.new("proc_bsdinfo")
    read_proc_info = function(pid)
        if ffi.C.proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, info, ffi.sizeof(info)) ~= ffi.sizeof(info) then
            return nil
        end
        return { foreground_pgrp = info.e_tpgid, name = ffi.string(info.pbi_name) }
    end
end

local function fullscreen_app_channel()
    if vim.bo.buftype ~= "terminal" then
        return nil
    end
    local chan = vim.bo.channel
    local info = chan and chan > 0 and vim.api.nvim_get_chan_info(chan)
    local pty = info and info.pty
    if not pty or pty == "" then
        return nil
    end
    local ok, shell_pid = pcall(vim.fn.jobpid, chan)
    local shell = ok and read_proc_info and read_proc_info(shell_pid)
    if shell then
        if shell.foreground_pgrp == shell_pid then
            return nil -- at the prompt
        end
        local leader = read_proc_info(shell.foreground_pgrp)
        if leader and FULLSCREEN_APPS[leader.name] then
            return chan
        end
    end
    -- Pipelines (git log | less) lead with another name: ask ps.
    return ps_finds_fullscreen_app(pty) and chan or nil
end

local function leader_passthrough(keys, desc)
    local seq = "<leader>" .. keys

    vim.keymap.set("i", seq, function()
        vim.api.nvim_feedkeys(vim.keycode("<C-o>" .. seq), "m", false)
    end, { silent = true, desc = desc })

    vim.keymap.set({ "x", "s" }, seq, function()
        vim.api.nvim_feedkeys(vim.keycode("<Esc>" .. seq), "m", false)
    end, { silent = true, desc = desc })

    vim.keymap.set("t", seq, function()
        -- \9 stays here: it hides the float an app may run in.
        local chan = keys ~= "9" and fullscreen_app_channel()
        if chan then
            vim.api.nvim_chan_send(chan, vim.keycode(seq))
            return
        end
        vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>" .. seq), "m", false)
    end, { silent = true, desc = desc })
end

leader_passthrough("1", "Toggle Explorer")
leader_passthrough("2", "Toggle Diffview")
leader_passthrough("3", "Toggle Lazygit")
leader_passthrough("9", "Toggle Floating Terminal")
leader_passthrough("tt", "Leader tt passthrough")
leader_passthrough("ff", "Find files passthrough")
leader_passthrough("ft", "Live grep passthrough")
leader_passthrough("?", "Shortcut help passthrough")
leader_passthrough("x", "Close buffer passthrough")
leader_passthrough("X", "Close other buffers passthrough")
leader_passthrough("f.", "Reveal file passthrough")
leader_passthrough("ob", "Open in browser passthrough")
leader_passthrough("of", "Open in Finder passthrough")
leader_passthrough("wr", "Resize mode passthrough")
leader_passthrough("[", "Back to previous file passthrough")
leader_passthrough("]", "Forward to next file passthrough")

vim.keymap.set("t", "<Esc>", function()
    local chan = fullscreen_app_channel()
    if chan then
        vim.api.nvim_chan_send(chan, "\27")
    else
        vim.api.nvim_feedkeys(vim.keycode("<C-\\><C-n>"), "n", false)
    end
end, { desc = "Exit terminal mode, or Esc to a full-screen app" })
vim.keymap.set("t", "<C-]>", function()
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
end, { desc = "Send Esc to terminal app" })

local function style_terminal_window(win)
    if vim.bo[vim.api.nvim_win_get_buf(win)].buftype ~= "terminal" then
        return
    end
    vim.wo[win].statusline = " "
    if vim.api.nvim_win_get_config(win).relative ~= "" then
        vim.wo[win].winbar = ""
    end
end
vim.api.nvim_create_autocmd({ "TermOpen", "BufEnter", "WinEnter" }, {
    callback = function()
        style_terminal_window(0)
    end,
})
-- Terminals a session restored before these autocmds existed.
vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
        vim.defer_fn(function()
            for _, win in ipairs(vim.api.nvim_list_wins()) do
                style_terminal_window(win)
            end
        end, 10)
    end,
})
