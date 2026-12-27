return {
    "mfussenegger/nvim-jdtls",
    ft = "java",

    config = function()
        local mason_path = vim.fn.stdpath("data") .. "/mason/packages/jdtls"

        local function jdtls_config_dir_name()
            if vim.fn.has("mac") == 1 then
                return vim.fn.system("uname -m"):match("arm64") and "config_mac_arm" or "config_mac"
            elseif vim.fn.has("win32") == 1 then
                return "config_win"
            end
            return vim.fn.system("uname -m"):match("arm") and "config_linux_arm" or "config_linux"
        end

        local os_config = jdtls_config_dir_name()
        local java_home = os.getenv("JAVA_HOME")
        if not java_home then
            vim.notify("jdtls: JAVA_HOME is not set. Java runtime config will be skipped.", vim.log.levels.WARN)
        end

        -- jdtls 1.62+ needs Java 25. Keg-only, so JAVA_HOME (21) stays the default.
        local jdtls_java = "/opt/homebrew/opt/openjdk@25/bin/java"
        if vim.fn.executable(jdtls_java) == 0 then
            jdtls_java = "java"
        end

        -- In a review (zsh/review.zsh) jdtls waits for a file opened with gf. It
        -- imports the whole repo and leaves a Gradle daemon: gigabytes for a diff
        -- that is only read.
        local function in_review_diff()
            return vim.env.NVIM_TOOL_TAB == "review" and require("diffview.lib").get_current_view() ~= nil
        end

        local function setup_jdtls()
            if in_review_diff() then
                return
            end
            -- No build.gradle/pom.xml: they root jdtls at a submodule.
            local root_markers = { "gradlew", "mvnw", "settings.gradle", "settings.gradle.kts", ".git" }
            local root_dir = vim.fs.root(0, root_markers)
            if not root_dir then
                return
            end

            local project_name = vim.fn.fnamemodify(root_dir, ":t") .. "-" .. vim.fn.sha256(root_dir):sub(1, 8)
            local workspace_dir = vim.fn.stdpath("data") .. "/jdtls-workspace/" .. project_name
            vim.fn.mkdir(workspace_dir, "p")

            local launcher = vim.fn.glob(mason_path .. "/plugins/org.eclipse.equinox.launcher_*.jar")
            if launcher == "" then
                vim.notify("jdtls: launcher jar not found. Run :MasonInstall jdtls", vim.log.levels.ERROR)
                return
            end

            local lombok_jar = mason_path .. "/lombok.jar"
            if vim.fn.filereadable(lombok_jar) == 0 then
                vim.notify(
                    "jdtls: lombok.jar not found at " .. lombok_jar .. ". Lombok annotations will not work.",
                    vim.log.levels.WARN
                )
                lombok_jar = nil
            end

            local cmd = {
                jdtls_java,
                "-Xms1g",
                "-Xmx6g",
                "-XX:+UseParallelGC",
                "-XX:GCTimeRatio=4",
                "-XX:AdaptiveSizePolicyWeight=90",
                "-XX:+UseStringDeduplication",
                "-Dsun.zip.disableMemoryMapping=true",
                "-Djdt.core.sharedIndexLocation=" .. vim.fn.stdpath("cache") .. "/jdtls-shared-index",
                "-Xlog:disable",
                "--add-modules=ALL-SYSTEM",
                "--add-opens",
                "java.base/java.util=ALL-UNNAMED",
                "--add-opens",
                "java.base/java.lang=ALL-UNNAMED",
                "-jar",
                launcher,
                "-configuration",
                mason_path .. "/" .. os_config,
                "-data",
                workspace_dir,
            }
            if lombok_jar then
                table.insert(cmd, 2, "-javaagent:" .. lombok_jar)
            end

            local config = {
                cmd = cmd,
                root_dir = root_dir,
                capabilities = require("blink.cmp").get_lsp_capabilities(),
                init_options = { bundles = {} },
                -- A busy jdtls can outlive nvim and corrupt the next one's workspace.
                exit_timeout = 3000,
                -- jdtls blocks init until the client answers this.
                commands = {
                    ["_java.reloadBundles.command"] = function()
                        return {}
                    end,
                },
                settings = {
                    java = {
                        configuration = {
                            runtimes = java_home
                                    and {
                                        { name = "JavaSE-21", path = java_home },
                                    }
                                or nil,
                        },
                        maxConcurrentBuilds = 4,
                        -- Not "build": generated sources live under build/generated.
                        project = {
                            resourceFilters = {
                                "node_modules",
                                "\\.git",
                                "\\.gradle",
                                "\\.idea",
                                "\\.claude",
                                "wiki",
                                "plans",
                            },
                        },
                        autobuild = { enabled = true },
                        references = { includeDecompiledSources = true },
                        completion = {
                            filteredTypes = { "com.sun.*", "io.micrometer.shaded.*", "java.awt.*", "jdk.*", "sun.*" },
                        },
                        import = {
                            gradle = {
                                enabled = true,
                                java = java_home and { home = java_home } or nil,
                                wrapper = { enabled = true, checksums = {} },
                                -- Offline once cached. A new dependency then needs a wiped workspace.
                                offline = { enabled = vim.fn.isdirectory(workspace_dir .. "/.metadata") == 1 },
                                arguments = "--configuration-cache --configuration-cache-problems=warn --parallel",
                            },
                            maven = { enabled = true },
                            exclusions = {
                                "**/node_modules/**",
                                "**/.metadata/**",
                                "**/archetype-resources/**",
                                "**/META-INF/maven/**",
                                "**/build/**",
                                "**/target/**",
                                "**/.gradle/**",
                                "**/bin/**",
                                "**/.git/**",
                            },
                        },
                    },
                },
                on_attach = function(client, bufnr)
                    local jdtls = require("jdtls")
                    local map = function(mode, lhs, rhs, desc)
                        vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
                    end
                    map("n", "<leader>co", jdtls.organize_imports, "Organize Imports")
                    map("n", "<leader>crv", jdtls.extract_variable, "Extract Variable")
                    map("n", "<leader>crc", jdtls.extract_constant, "Extract Constant")
                    map("v", "<leader>crm", function()
                        jdtls.extract_method(true)
                    end, "Extract Method")
                end,
                handlers = {
                    ["language/status"] = function() end,
                },
            }

            -- The first import runs before didChangeConfiguration, so send them now.
            config.init_options.settings = config.settings

            -- Strict root match: stop a parent project's jdtls from attaching.
            local bufnr = vim.api.nvim_get_current_buf()
            for _, client in ipairs(vim.lsp.get_clients({ name = "jdtls" })) do
                if client.config.root_dir == root_dir then
                    vim.lsp.buf_attach_client(bufnr, client.id)
                    return
                end
            end
            require("jdtls").start_or_attach(config)
        end

        vim.api.nvim_create_autocmd("FileType", {
            pattern = "java",
            callback = setup_jdtls,
        })
        if vim.env.NVIM_TOOL_TAB == "review" then
            -- The diff loaded the file already, so gf fires no FileType.
            vim.api.nvim_create_autocmd("BufEnter", {
                callback = function(args)
                    if vim.bo[args.buf].filetype == "java" then
                        setup_jdtls()
                    end
                end,
            })
        end

        if vim.bo.filetype == "java" then
            setup_jdtls()
        end
    end,
}
