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

        -- "JavaSE-25" for a JDK 25 home: jdtls matches runtimes by this name.
        local function runtime_name(home)
            local file = io.open(home .. "/release")
            if not file then
                return nil
            end
            local version = file:read("*a"):match('JAVA_VERSION="([^"]+)"')
            file:close()
            local major = version and (version:match("^1%.(%d+)") or version:match("^(%d+)"))
            if not major then
                return nil
            end
            return "JavaSE-" .. (tonumber(major) <= 8 and "1." .. major or major)
        end

        -- Only when JAVA_HOME is not the JDK that runs jdtls: jdtls registers its own.
        -- A second entry for that JDK, or a wrong name, makes jdtls change the JDK
        -- of the projects between starts. Each change rebuilds every project.
        local runtimes
        if java_home then
            local jdtls_bin = vim.uv.fs_realpath(vim.fn.exepath(jdtls_java))
            local name = runtime_name(java_home)
            if name and jdtls_bin ~= vim.uv.fs_realpath(java_home .. "/bin/java") then
                runtimes = { { name = name, path = java_home } }
            end
        end

        -- In a review (zsh/lgtm.zsh) jdtls waits for a file opened with gf. It
        -- imports the whole repo and leaves a Gradle daemon: gigabytes for a diff
        -- that is only read.
        local function in_review_diff()
            return vim.env.NVIM_TOOL_TAB == "review" and require("diffview.lib").get_current_view() ~= nil
        end

        -- On exit nvim sends shutdown and exit, then leaves. jdtls saves the workspace
        -- alone for 1-3 s. To wait for the process made :qa that much slower.
        local exit_sent = {}
        local function track_exit(client)
            if exit_sent[client.id] ~= nil then
                return
            end
            exit_sent[client.id] = false
            local notify = client.rpc.notify
            client.rpc.notify = function(method, ...)
                if method == "exit" then
                    exit_sent[client.id] = true
                end
                return notify(method, ...)
            end
        end

        -- True while a jdtls whose nvim is gone still runs on this workspace.
        -- A second jdtls on a workspace that is being saved corrupts it.
        local function last_session_saving(workspace_dir)
            if vim.fn.executable("ps") == 0 then
                return false
            end
            local out = vim.system({ "ps", "-axww", "-o", "pid=,ppid=,command=" }, { text = true }):wait().stdout
            local command_of, parents = {}, {}
            for line in vim.gsplit(out or "", "\n") do
                local pid, ppid, command = line:match("^%s*(%d+)%s+(%d+)%s+(.*)$")
                if pid then
                    command_of[pid] = command
                    if vim.endswith(command, "-data " .. workspace_dir) then
                        parents[#parents + 1] = ppid
                    end
                end
            end
            for _, ppid in ipairs(parents) do
                if not (command_of[ppid] or ""):find("nvim", 1, true) then
                    return true
                end
            end
            return false
        end

        local WAITING = "jdtls: waiting for the last session to save"
        local WAIT_POLL_MS, WAIT_MAX_POLLS = 300, 50
        local waiting = {} -- [workspace_dir] = { [bufnr] = true }
        local waited = {} -- [workspace_dir] = true: start now
        local setup_jdtls

        local function start_after_last_session(workspace_dir, bufnr)
            if waiting[workspace_dir] then
                waiting[workspace_dir][bufnr] = true
                return
            end
            waiting[workspace_dir] = { [bufnr] = true }
            local progress = require("ui.lsp-progress")
            progress.hold(WAITING)
            local polls = 0
            local timer = vim.uv.new_timer()
            timer:start(
                WAIT_POLL_MS,
                WAIT_POLL_MS,
                vim.schedule_wrap(function()
                    if not waiting[workspace_dir] then
                        return
                    end
                    polls = polls + 1
                    if polls < WAIT_MAX_POLLS and last_session_saving(workspace_dir) then
                        return
                    end
                    timer:stop()
                    timer:close()
                    local buffers = waiting[workspace_dir]
                    waiting[workspace_dir] = nil
                    progress.release(WAITING)
                    for buf in pairs(buffers) do
                        if vim.api.nvim_buf_is_valid(buf) then
                            waited[workspace_dir] = true
                            vim.api.nvim_buf_call(buf, setup_jdtls)
                        end
                    end
                    waited[workspace_dir] = nil
                end)
            )
        end

        setup_jdtls = function()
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
            local imported = vim.fn.isdirectory(workspace_dir .. "/.metadata") == 1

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
            if not imported then
                -- First import only: it reuses the jar indexes of other workspaces and
                -- saves where they are. With the flag, a later start writes that list
                -- again for each jar and blocks every search for 5 s.
                table.insert(
                    cmd,
                    2,
                    "-Djdt.core.sharedIndexLocation=" .. vim.fn.stdpath("cache") .. "/jdtls-shared-index"
                )
            end

            local config = {
                cmd = cmd,
                root_dir = root_dir,
                capabilities = require("blink.cmp").get_lsp_capabilities(),
                init_options = { bundles = {} },
                -- jdtls blocks init until the client answers this.
                commands = {
                    ["_java.reloadBundles.command"] = function()
                        return {}
                    end,
                },
                settings = {
                    java = {
                        configuration = runtimes and { runtimes = runtimes } or nil,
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
                                offline = { enabled = imported },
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
                                    -- A review is itself in .git (zsh/lgtm.zsh): this would exclude all of it.
                                not root_dir:find("/.git/", 1, true) and "**/.git/**" or nil,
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
            if not waited[workspace_dir] and last_session_saving(workspace_dir) then
                start_after_last_session(workspace_dir, bufnr)
                return
            end
            local client_id = require("jdtls").start_or_attach(config)
            local client = client_id and vim.lsp.get_client_by_id(client_id)
            if client then
                track_exit(client)
            end
            -- A review starts jdtls on BufEnter, with no FileType to start the spinner.
            require("ui.lsp-progress").watch()
        end

        vim.api.nvim_create_autocmd("VimLeavePre", {
            callback = function()
                local clients = vim.lsp.get_clients({ name = "jdtls" })
                for _, client in ipairs(clients) do
                    -- stop() on a client that stops already kills the server.
                    if not client:is_stopped() then
                        client:stop(false)
                    end
                end
                -- exit follows the answer to shutdown, a few ms later.
                vim.wait(2000, function()
                    for _, client in ipairs(clients) do
                        if exit_sent[client.id] == false and not client.rpc.is_closing() then
                            return false
                        end
                    end
                    return true
                end, 5)
            end,
        })

        vim.api.nvim_create_autocmd("FileType", {
            pattern = "java",
            callback = function()
                setup_jdtls()
            end,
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
