local api = vim.api
local fn = vim.fn
local floats = require("floating-helpers")
local term_env = require("term-env")
local state = { buf = -1, win = -1 }

local function create_floating_window()
	return floats.open({
		buf = state.buf,
		width = 0.8,
		height = 0.8,
		label = "the floating terminal",
	})
end

local function toggle_term()
	if api.nvim_win_is_valid(state.win) then
		api.nvim_win_hide(state.win)
		return
	end

	state.buf, state.win = create_floating_window()
	if state.paint then
		state.paint()
	end

	if vim.bo[state.buf].buftype ~= "terminal" then
		-- :terminal replaces the window's buffer rather than converting it, so
		-- the scratch buffer and everything attached to it is thrown away.
		-- Re-read and guard the real one, or Ctrl-hjkl walks out of the float.
		term_env.without_tmux(vim.cmd.terminal)
		state.buf = api.nvim_get_current_buf()
		vim.bo[state.buf].buflisted = false -- prevent it from appearing in bufferline
		floats.make_modal(state.buf, "the floating terminal")
		-- Hide rather than close: \9 is a toggle, and the shell inside it keeps
		-- its history, its cwd and whatever is running.
		state.paint = floats.close_button(function()
			return state.win
		end, state.buf, {
			on_close = function()
				if api.nvim_win_is_valid(state.win) then
					api.nvim_win_hide(state.win)
					state.win = -1
				end
			end,
		})
	end

	-- Ensure the terminal starts in insert mode
  vim.cmd.startinsert()
end

api.nvim_create_user_command("FloatingTerminal", toggle_term, {})
-- <leader>9: Toggle Terminal (floating)
vim.keymap.set({ "n", "t" }, "<leader>9", toggle_term, { desc = "Toggle floating terminal" })

-- A window a terminal may take over.
local is_editing_window = require("edit-windows").is_editing

-- The folder under the cursor in Neo-tree: a directory itself, or a file's
-- parent. nil outside Neo-tree or on a line with no path.
local function neo_tree_dir()
	if vim.bo.filetype ~= "neo-tree" then
		return nil
	end
	local ok, manager = pcall(require, "neo-tree.sources.manager")
	local state = ok and manager.get_state_for_window()
	local node = state and state.tree and state.tree:get_node()
	local path = node and node.path
	if not path then
		return nil
	end
	if node.type ~= "directory" then
		path = fn.fnamemodify(path, ":h")
	end
	return fn.isdirectory(path) == 1 and path or nil
end

-- <leader>tt: Open a real terminal as a bufferline tab. From Neo-tree it
-- starts in the folder under the cursor.
vim.keymap.set("n", "<leader>tt", function()
	-- Read it before the window changes.
	local dir = neo_tree_dir()

	-- "enew" replaces the current window's buffer, so from Neo-tree it hands
	-- the sidebar to the terminal. Pick an editing window up front, splitting
	-- one off if there is none.
	local target = nil
	if is_editing_window(api.nvim_get_current_win()) then
		target = api.nvim_get_current_win()
	else
		for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
			if is_editing_window(win) then
				target = win
				break
			end
		end
	end

	if target then
		api.nvim_set_current_win(target)
	else
		vim.cmd("rightbelow vsplit")
	end

	vim.cmd("enew")
	if dir then
		-- jobstart takes the cwd per job. :lcd would stick to the window and
		-- end up in the saved session.
		fn.jobstart(vim.o.shell, { term = true, cwd = dir, env = term_env.job_env })
	else
		term_env.without_tmux(function()
			vim.cmd("terminal")
		end)
	end
	vim.cmd("startinsert")
end, { desc = "Open terminal as tab" })
