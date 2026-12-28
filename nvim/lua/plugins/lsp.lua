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

            -- A server that is still starting has no client on the buffer, and the picker
            -- only reports "no client attached". Wait for the server, then run.
            local pending
            local function when_ready(method, run)
                local buf = vim.api.nvim_get_current_buf()
                local function ready()
                    return #vim.lsp.get_clients({ bufnr = buf, method = method }) > 0
                end
                local function starting()
                    -- jdtls waits for the server of the last session before it starts.
                    if require("ui.lsp-progress").held() then
                        return true
                    end
                    -- _uninitialized is private. If nvim drops it, this is false and run() reports.
                    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })) do
                        if not client.initialized then
                            return true
                        end
                    end
                    return false
                end
                local function cancel()
                    if pending then
                        pending:stop()
                        pending:close()
                        pending = nil
                    end
                end

                cancel()
                if ready() or not starting() then
                    return run()
                end

                local win, cursor = vim.api.nvim_get_current_win(), vim.api.nvim_win_get_cursor(0)
                -- jdtls registers its methods a moment after it attaches.
                local grace = 10
                local timer = vim.uv.new_timer()
                pending = timer
                vim.notify("LSP is starting. The jump runs when the server is ready.")
                timer:start(
                    200,
                    200,
                    vim.schedule_wrap(function()
                        if pending ~= timer then
                            return
                        end
                        local same_place = vim.api.nvim_get_current_win() == win
                            and vim.api.nvim_get_current_buf() == buf
                            and vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
                        if same_place and not ready() then
                            grace = starting() and grace or grace - 1
                            if grace > 0 then
                                return
                            end
                        end
                        cancel()
                        if same_place then
                            run()
                        end
                    end)
                )
            end

            local function picker_or_builtin(picker, method, builtin)
                return function()
                    when_ready(method, function()
                        local ok, fzf = pcall(require, "fzf-lua")
                        if ok then
                            fzf[picker]({ jump1 = true, ignore_current_line = true })
                        else
                            builtin()
                        end
                    end)
                end
            end

            vim.keymap.set("n", "K", vim.lsp.buf.hover, { desc = "Hover documentation" })
            vim.keymap.set(
                "n",
                "gi",
                picker_or_builtin("lsp_implementations", "textDocument/implementation", vim.lsp.buf.implementation),
                { desc = "Go to implementation" }
            )
            vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
            vim.keymap.set("n", "gD", vim.lsp.buf.declaration, { desc = "Go to declaration" })
            vim.keymap.set(
                "n",
                "gr",
                picker_or_builtin("lsp_references", "textDocument/references", vim.lsp.buf.references),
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
