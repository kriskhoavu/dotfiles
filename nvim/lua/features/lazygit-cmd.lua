-- How lazygit starts inside nvim, shared by lazygit-float.lua (\3) and
-- org-git.lua (\4), so both agree on the config merge and the editor shim.
local M = {}

-- Returns the argv and the shim lazygit's `e` runs. Paths come from stdpath:
-- the repo path contains spaces.
function M.build()
    local config_dir = vim.fn.stdpath("config")
    local configs = {}

    -- The personal config is unmanaged, so only if present. `-ucf` merges left to
    -- right, overlay last.
    local user_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config"), "lazygit", "config.yml")
    if vim.uv.fs_stat(user_config) then
        table.insert(configs, user_config)
    end
    -- Theme half for the current appearance, as zsh/git-stuff.zsh does; lazygit
    -- reads only config.yml by default, so floats would always be dark.
    local theme = require("ui.theme-mode").is_light and "theme-light.yml" or "theme-dark.yml"
    local theme_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config"), "lazygit", theme)
    if vim.uv.fs_stat(theme_config) then
        table.insert(configs, theme_config)
    end

    table.insert(configs, vim.fs.joinpath(config_dir, "lazygit-nvim.yml"))

    return { "lazygit", "--use-config-file", table.concat(configs, ",") },
        vim.fs.joinpath(config_dir, "scripts", "lazygit-open.sh")
end

-- Starts lazygit in the current buffer, which becomes its terminal. Returns the
-- buffer.
--   cwd       the repo (default: nvim's cwd)
--   handler   global Lua function the `e` shim calls (default: LazygitOpenFile)
--   on_exit   called when lazygit quits
--   on_enter  called each time the terminal is entered, see M.attach
function M.start(opts)
    opts = opts or {}
    local cmd, shim = M.build()
    -- An argv list, not a shell string: the `-ucf` paths contain spaces. The
    -- shim and handler travel in the environment, so the YAML never names them.
    vim.fn.jobstart(cmd, {
        term = true,
        cwd = opts.cwd,
        env = vim.tbl_extend(
            "error",
            require("util.term-env").job_env,
            { LAZYGIT_NVIM_OPEN = shim, LAZYGIT_NVIM_FN = opts.handler }
        ),
        on_exit = opts.on_exit,
    })
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buflisted = false
    M.attach(buf, opts.on_enter)
    return buf
end

-- Opens lazygit's `e` target: the RPC handlers' shared tail.
function M.edit(path, line)
    vim.cmd.edit(vim.fn.fnameescape(path))
    line = tonumber(line) or 0
    if line > 0 then
        pcall(vim.api.nvim_win_set_cursor, 0, { line, 0 })
    end
end

-- Per-terminal keys: Esc goes to lazygit (the global map would steal it), and
-- re-entry lands in terminal mode. on_enter runs after.
function M.attach(buf, on_enter)
    vim.keymap.set("t", "<Esc>", "<Esc>", { buffer = buf, silent = true, desc = "Send Esc to lazygit" })
    vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
        buffer = buf,
        callback = function()
            if vim.api.nvim_get_current_buf() == buf and vim.bo[buf].buftype == "terminal" then
                vim.cmd.startinsert()
                if on_enter then
                    on_enter()
                end
            end
        end,
    })
end

return M
