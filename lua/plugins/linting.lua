-- Linter Configuration (nvim-lint)
-- All linters should be installed globally.
-- See docs/install.md for installation instructions.
-- Note: Trigger linting manually with <leader>ll
-- Note: biome is handled via LSP (see after/lsp/biome.lua)
return {
    "mfussenegger/nvim-lint",
    keys = {
        {
            "<leader>ll",
            function()
                local lint = require("lint")
                lint.try_lint()
                local ft = vim.bo.filetype
                local linters = lint.linters_by_ft[ft] or {}
                if #linters > 0 then
                    vim.notify(
                        "Linting triggered: " .. table.concat(linters, ", "),
                        vim.log.levels.INFO
                    )
                else
                    vim.notify("No linters configured for filetype: " .. ft, vim.log.levels.WARN)
                end
            end,
            desc = "Trigger linting for current file",
        },
    },
    config = function()
        local lint = require("lint")

        lint.linters_by_ft = {
            json = { "jsonlint" },
            jsonc = { "jsonlint" },
            go = { "golangcilint" },
            python = { "ruff" },
            dockerfile = { "hadolint" },
            yaml = { "yamllint" },
            yml = { "yamllint" },
            c = { "cppcheck" },
            cpp = { "cppcheck" },
            markdown = { "markdownlint-cli2" },
            toml = { "tombi" },
            proto = { "buf_lint" },
            -- JS/TS/Astro: oxlint
            javascript = { "oxlint" },
            javascriptreact = { "oxlint" },
            typescript = { "oxlint" },
            typescriptreact = { "oxlint" },
            astro = { "oxlint" },
        }
    end,
}
