-- Local Mason registry. lsp.lua lists it before mason-org/mason-registry, so a
-- package here replaces the upstream one of the same name.
--
-- jdtls: upstream 1.64.0 points to a snapshot Eclipse deleted (404).
-- Remove this entry when one of these is merged:
--   https://github.com/mason-org/mason-registry/pull/18478
--   https://github.com/mason-org/mason-registry/pull/18482
return {
    jdtls = "mason-overrides.jdtls",
}
