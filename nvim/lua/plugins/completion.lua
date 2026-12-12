-- version = "1.*" fetches the prebuilt Rust matcher. Without it blink warns.
return {
    "saghen/blink.cmp",
    version = "1.*",
    event = "InsertEnter",
    dependencies = { "rafamadriz/friendly-snippets" },
    opts = {
        enabled = function()
            return vim.bo.buftype ~= "prompt" and not vim.b.bigfile
        end,
        keymap = {
            preset = "none",
            ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
            ["<C-e>"] = { "hide", "fallback" },
            ["<CR>"] = { "accept", "fallback" },
            -- No menu: tmux navigator.
            ["<C-j>"] = { "select_next", "fallback" },
            ["<C-k>"] = { "select_prev", "fallback" },
            ["<C-f>"] = { "scroll_documentation_down", "fallback" },
            ["<C-b>"] = { "scroll_documentation_up", "fallback" },
            ["<Tab>"] = { "select_next", "snippet_forward", "fallback" },
            ["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" },
        },
        completion = {
            menu = { border = "rounded" },
            documentation = { auto_show = true, window = { border = "rounded" } },
        },
        sources = {
            default = { "lsp", "snippets", "buffer", "path" },
        },
        cmdline = { enabled = false },
    },
}
