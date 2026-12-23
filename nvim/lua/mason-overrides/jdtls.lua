-- Copy of mason-registry packages/jdtls/package.yaml with the 1.64.0 release
-- tarball (milestones/, timestamp 202612071418) instead of the deleted snapshot.
local tarball = "https://download.eclipse.org/jdtls/milestones/1.64.0/jdt-language-server-1.64.0-202612071418.tar.gz"
local lombok = "https://projectlombok.org/downloads/lombok.jar"

return {
    name = "jdtls",
    description = "Java language server.",
    homepage = "https://github.com/eclipse/eclipse.jdt.ls",
    licenses = { "EPL-2.0" },
    languages = { "Java" },
    categories = { "LSP" },
    source = {
        id = "pkg:generic/eclipse/eclipse.jdt.ls@v1.64.0",
        download = {
            { target = { "darwin_x64", "darwin_arm64" }, files = { ["jdtls.tar.gz"] = tarball, ["lombok.jar"] = lombok }, config = "config_mac/" },
            { target = "linux", files = { ["jdtls.tar.gz"] = tarball, ["lombok.jar"] = lombok }, config = "config_linux/" },
            { target = "win", files = { ["jdtls.tar.gz"] = tarball, ["lombok.jar"] = lombok }, config = "config_win/" },
        },
    },
    schemas = {
        lsp = "vscode:https://raw.githubusercontent.com/redhat-developer/vscode-java/master/package.json",
    },
    bin = { jdtls = "python:bin/jdtls" },
    share = {
        ["jdtls/lombok.jar"] = "lombok.jar",
        ["jdtls/plugins/"] = "plugins/",
        ["jdtls/config/"] = "{{source.download.config}}",
    },
    neovim = { lspconfig = "jdtls" },
}
