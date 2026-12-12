-- How lazygit starts inside nvim, shared by \3 and \4.
local M = {}

function M.command()
    local config_dir = vim.fn.stdpath("config")
    local configs = {}

    local user_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config"), "lazygit", "config.yml")
    if vim.uv.fs_stat(user_config) then
        table.insert(configs, user_config)
    end
    -- lazygit reads only config.yml, so add the theme or floats stay dark.
    local theme = require("ui.theme-mode").is_light and "theme-light.yml" or "theme-dark.yml"
    local theme_config = vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config"), "lazygit", theme)
    if vim.uv.fs_stat(theme_config) then
        table.insert(configs, theme_config)
    end

    table.insert(configs, vim.fs.joinpath(config_dir, "lazygit-nvim.yml"))

    return { "lazygit", "--use-config-file", table.concat(configs, ",") },
        vim.fs.joinpath(config_dir, "scripts", "lazygit-open.sh")
end

function M.start(opts)
    opts = opts or {}
    local cmd, shim = M.command()
    -- An argv list, not a shell string: the -ucf paths contain spaces.
    vim.fn.jobstart(cmd, {
        term = true,
        cwd = opts.cwd,
        env = vim.tbl_extend(
            "error",
            require("util.terminal-env").job_env,
            { LAZYGIT_NVIM_OPEN = shim, LAZYGIT_NVIM_FN = opts.handler }
        ),
        on_exit = opts.on_exit,
    })
    local buf = vim.api.nvim_get_current_buf()
    vim.bo[buf].buflisted = false
    M.setup_terminal_keys(buf, opts.on_enter)
    return buf
end

function M.open_file(path, line)
    vim.cmd.edit(vim.fn.fnameescape(path))
    line = tonumber(line) or 0
    if line > 0 then
        pcall(vim.api.nvim_win_set_cursor, 0, { line, 0 })
    end
end

-- Esc must reach lazygit, else the global map steals it.
function M.setup_terminal_keys(buf, on_enter)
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
