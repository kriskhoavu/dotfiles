return {
    {
        "williamboman/mason.nvim",
        cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUpdate", "MasonLog" },
        -- core.options puts mason/bin on PATH, so servers start without loading mason.
        dependencies = { "williamboman/mason-lspconfig.nvim" },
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
                -- mason-overrides first: its packages win over upstream ones.
                registries = { "lua:mason-overrides", "github:mason-org/mason-registry" },
            })
            -- After mason.setup(): it reads mason's registry.
            require("mason-lspconfig").setup({
                ensure_installed = { "lua_ls", "ts_ls", "eslint", "yamlls", "bashls", "helm_ls", "jdtls", "gopls" },
                -- nvim-jdtls starts jdtls. A second one from here outlived nvim.
                automatic_enable = { exclude = { "jdtls" } },
            })
        end,
    },
    {
        "neovim/nvim-lspconfig",
        -- BufReadPre: enable() autocmds exist before the first FileType.
        event = { "BufReadPre", "BufNewFile" },
        dependencies = { "saghen/blink.cmp" }, -- before capabilities
        config = function()
            local capabilities = require("blink.cmp").get_lsp_capabilities()
            local simple_servers = { "ts_ls", "eslint", "yamlls", "bashls", "helm_ls", "gopls" }

            for _, server in ipairs(simple_servers) do
                vim.lsp.config(server, {
                    capabilities = capabilities,
                })
            end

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

            vim.lsp.enable({ "lua_ls", "ts_ls", "eslint", "yamlls", "bashls", "helm_ls", "gopls" }, true)

            local function picker_or_builtin(picker, builtin)
                return function()
                    local ok, fzf = pcall(require, "fzf-lua")
                    if ok then
                        fzf[picker]({ jump1 = true, ignore_current_line = true })
                    else
                        builtin()
                    end
                end
            end

            vim.keymap.set("n", "K", vim.lsp.buf.hover, { desc = "Hover documentation" })
            vim.keymap.set(
                "n",
                "gi",
                picker_or_builtin("lsp_implementations", vim.lsp.buf.implementation),
                { desc = "Go to implementation" }
            )
            vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
            vim.keymap.set("n", "gD", vim.lsp.buf.declaration, { desc = "Go to declaration" })
            vim.keymap.set(
                "n",
                "gr",
                picker_or_builtin("lsp_references", vim.lsp.buf.references),
                { desc = "Find references" }
            )
            vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, { desc = "Rename symbol" })
            vim.keymap.set({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, { desc = "Code action" })
            vim.keymap.set("n", "gs", vim.lsp.buf.signature_help, { desc = "Signature help" })

            vim.keymap.set("n", "[d", function()
                vim.diagnostic.jump({ count = -1 })
            end, { desc = "Previous diagnostic" })
            vim.keymap.set("n", "]d", function()
                vim.diagnostic.jump({ count = 1 })
            end, { desc = "Next diagnostic" })
            vim.keymap.set("n", "<leader>e", vim.diagnostic.open_float, { desc = "Show diagnostic" })
            vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Diagnostics to location list" })

            vim.keymap.set("n", "<leader>fm", function()
                require("fzf-lua").lsp_document_symbols()
            end, { desc = "Find methods in file" })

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
