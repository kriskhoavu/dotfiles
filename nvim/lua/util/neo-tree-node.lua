local M = {}

function M.node(source)
    if not source and vim.bo.filetype ~= "neo-tree" then
        return nil
    end
    local ok, manager = pcall(require, "neo-tree.sources.manager")
    if not ok then
        return nil
    end
    local state
    if source then
        state = manager.get_state(source)
    else
        state = manager.get_state_for_window()
    end
    -- The tree window, and so its cursor, can be gone.
    local found, node = false, nil
    if state and state.tree then
        found, node = pcall(state.tree.get_node, state.tree)
    end
    return found and node or nil
end

function M.path(source)
    local node = M.node(source)
    if node and (node.type == "file" or node.type == "directory") and node.path then
        return node.path
    end
    return nil
end

function M.dir(source)
    local node = M.node(source)
    local path = node and node.path
    if not path then
        return nil
    end
    if node.type ~= "directory" then
        path = vim.fn.fnamemodify(path, ":h")
    end
    return vim.fn.isdirectory(path) == 1 and path or nil
end

return M
