return {
    {
        "williamboman/mason.nvim",
        -- Loads on demand (:Mason) or as a dep of mason-lspconfig
        cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUpdate", "MasonLog" },
        config = function()
            require("mason").setup({
                ui = {
                    border = "rounded",
                    icons = {
                        package_pending = "➜",
                        package_installed = "✓",
                        package_uninstalled = "✗",
                    },
                },
                max_concurrent_installers = 4,
            })
        end,
    },
    {
        "williamboman/mason-lspconfig.nvim",
        lazy = true, -- loads only as a dep of nvim-lspconfig
        dependencies = { "williamboman/mason.nvim" },
        config = function()
            require("mason-lspconfig").setup({
                ensure_installed = { "lua_ls", "ts_ls", "eslint", "yamlls", "bashls", "helm_ls", "jdtls" },
                -- nvim-jdtls starts jdtls (lsp-jdtls.lua). Left enabled here, a second,
                -- untuned jdtls started for Java files outside a project and outlived nvim.
                automatic_enable = { exclude = { "jdtls" } },
            })
        end,
    },
    {
        "neovim/nvim-lspconfig",
        -- BufReadPre fires before FileType detection, so vim.lsp.enable() autocmds
        -- are in place before LSP needs to attach for the first opened file
        event = { "BufReadPre", "BufNewFile" },
        dependencies = {
            "williamboman/mason-lspconfig.nvim",
            "saghen/blink.cmp", -- must be loaded before lsp capabilities are built
        },
        config = function()
            local capabilities = require("blink.cmp").get_lsp_capabilities()
            local simple_servers = { "ts_ls", "eslint", "yamlls", "bashls", "helm_ls" }

            for _, server in ipairs(simple_servers) do
                vim.lsp.config(server, {
                    capabilities = capabilities,
                })
            end

            -- Lua LSP's special config
            vim.lsp.config("lua_ls", {
                cmd = { "lua-language-server" },
                capabilities = capabilities,
                settings = {
                    Lua = {
                        diagnostics = { globals = { "vim" } },
                        workspace = {
                            checkThirdParty = false,
                            library = { vim.env.VIMRUNTIME },
                        },
                        telemetry = { enable = false },
                    },
                },
            })

            -- Enable LSP servers
            vim.lsp.enable({ "lua_ls", "ts_ls", "eslint", "yamlls", "bashls", "helm_ls" }, true)

            -- The pickers that can return many results go through fzf-lua, which
            -- shows each hit in its file beside the list -- reading a reference
            -- no longer means opening it and coming back. Falls back to the
            -- builtin, which fills the quickfix list, if fzf-lua is missing.
            -- jump1 skips the picker when there is only one hit.
            local function lsp_list(picker, builtin)
                return function()
                    local ok, fzf = pcall(require, "fzf-lua")
                    if ok then
                        fzf[picker]({ jump1 = true, ignore_current_line = true })
                    else
                        builtin()
                    end
                end
            end

            -- LSP Keymaps
            vim.keymap.set("n", "K", vim.lsp.buf.hover, { desc = "Hover documentation" })
            vim.keymap.set(
                "n",
                "gi",
                lsp_list("lsp_implementations", vim.lsp.buf.implementation),
                { desc = "Go to implementation" }
            )
            vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
            vim.keymap.set("n", "gD", vim.lsp.buf.declaration, { desc = "Go to declaration" })
            vim.keymap.set("n", "gr", lsp_list("lsp_references", vim.lsp.buf.references), { desc = "Find references" })
            vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, { desc = "Rename symbol" })
            vim.keymap.set({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, { desc = "Code action" })
            vim.keymap.set("n", "gs", vim.lsp.buf.signature_help, { desc = "Signature help" })

            -- Diagnostic Keymaps
            vim.keymap.set("n", "[d", function()
                vim.diagnostic.jump({ count = -1 })
            end, { desc = "Previous diagnostic" })
            vim.keymap.set("n", "]d", function()
                vim.diagnostic.jump({ count = 1 })
            end, { desc = "Next diagnostic" })
            vim.keymap.set("n", "<leader>e", vim.diagnostic.open_float, { desc = "Show diagnostic" })
            vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Diagnostics to location list" })

            vim.keymap.set("n", "<leader>fm", function()
                local filetype = vim.bo.filetype
                local symbols_map = {
                    python = "Function",
                    javascript = "Function",
                    typescript = "Function",
                    java = "Class",
                    lua = "Function",
                    go = { "Method", "Struct", "Interface" },
                }
                local symbols = symbols_map[filetype] or "Function"
                require("fzf-lua").lsp_document_symbols({ symbols = symbols })
            end, { desc = "Find functions/classes in file" })

            -- Diagnostic UI config
            vim.diagnostic.config({
                virtual_text = { prefix = "●" },
                signs = true,
                underline = true,
                update_in_insert = false,
                severity_sort = true,
                float = {
                    border = "rounded",
                    source = true,
                },
            })
        end,
    },
}
