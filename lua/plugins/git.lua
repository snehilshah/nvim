local icons = require("icons")
local solid_bar = icons.misc.vertical_bar
local dashed_bar = icons.misc.dashed_bar
local delete_up = icons.misc.top_score
local delete_down = icons.misc.under_score
local change_gutter = icons.misc.change_gutter

local function open_line_commit_in_codediff()
    local file = vim.api.nvim_buf_get_name(0)
    if file == "" then
        vim.notify("Current buffer is not a file", vim.log.levels.ERROR)
        return
    end

    local line = vim.api.nvim_win_get_cursor(0)[1]
    local directory = vim.fs.dirname(file)
    local filename = vim.fs.basename(file)

    vim.system({
        "git",
        "-C",
        directory,
        "blame",
        "--line-porcelain",
        "-L",
        line .. "," .. line,
        "--",
        filename,
    }, { text = true }, function(result)
        vim.schedule(function()
            if result.code ~= 0 then
                vim.notify(
                    vim.trim(result.stderr or "Unable to find commit for line"),
                    vim.log.levels.ERROR
                )
                return
            end

            local commit = (result.stdout or ""):match("^([0-9a-f]+)")
            if not commit or commit:match("^0+$") then
                vim.notify("This line has not been committed yet", vim.log.levels.INFO)
                return
            end

            vim.cmd(
                ("CodeDiff --repo %s %s^ %s"):format(vim.fn.fnameescape(directory), commit, commit)
            )
        end)
    end)
end

return {
    {
        "lewis6991/gitsigns.nvim",
        event = { "BufReadPre", "BufNewFile" },
        opts = {
            signs = {
                add = { text = solid_bar },
                change = { text = solid_bar },
                delete = { text = delete_down },
                topdelete = { text = delete_up },
                changedelete = { text = change_gutter },
                untracked = { text = dashed_bar },
            },
            signs_staged = {
                add = { text = solid_bar },
                change = { text = solid_bar },
                delete = { text = delete_down },
                topdelete = { text = delete_up },
                changedelete = { text = change_gutter },
                untracked = { text = dashed_bar },
            },
            preview_config = {
                border = "rounded",
            },
            current_line_blame = false, -- Toggle with `:Gitsigns toggle_current_line_blame`
            signs_staged_enable = true, -- show the signs mentioned in signs_staged at the top of the config
            gh = true,
            signcolumn = true,
            numhl = true,
            linehl = false,
            word_diff = false,
            watch_gitdir = {
                interval = 1000,
                follow_files = true,
            },
            attach_to_untracked = true,
            current_line_blame_opts = {
                virt_text = true,
                virt_text_pos = "right_align", -- 'eol' | 'overlay' | 'right_align'
                delay = 400,
                ignore_whitespace = false,
            },
            current_line_blame_formatter = " <author>, <summary> - <author_time:%d %b %Y, %H:%M>",
            sign_priority = 6,
            status_formatter = nil,
            update_debounce = 200,
            max_file_length = 40000,
        },
        keys = {
            {
                "[g",
                function()
                    require("gitsigns").nav_hunk("prev", { wrap = true, target = "all" })
                end,
                desc = "<- hunk",
            },
            {
                "]g",
                function()
                    require("gitsigns").nav_hunk("next", { wrap = true, target = "all" })
                end,
                desc = "-> Hunk",
            },
            -- Show who last modified the current line (popup with commit info)
            {
                "<leader>gb",
                function()
                    require("gitsigns").blame_line({ full = true })
                end,
                desc = "[g]it [b]lame line details",
            },
            -- Show git blame annotations for every line in the buffer (full buffer blame view)
            {
                "<leader>gB",
                function()
                    require("gitsigns").blame()
                end,
                desc = "[g]it [B]lame buffer",
            },
            -- Toggle persistent inline blame on every line (virtual text at end of each line)
            {
                "<leader>GB",
                function()
                    require("gitsigns").toggle_current_line_blame()
                end,
                desc = "[B]lame mode",
            },
            -- Open every file changed by the commit responsible for the current line in CodeDiff.
            {
                "<leader>gC",
                open_line_commit_in_codediff,
                desc = "[g]it line [C]ommit in CodeDiff",
            },
            -- Show hunk diff in a floating popup window
            {
                "<leader>gP",
                function()
                    require("gitsigns").preview_hunk()
                end,
                desc = "[g]it [P]review Hunk",
            },
            -- Show hunk diff inline directly in the buffer (overlaid on the code)
            {
                "<leader>gp",
                function()
                    require("gitsigns").preview_hunk_inline()
                end,
                desc = "[g]it [p]review Hunk (Inline)",
            },
            -- Discard changes in the current hunk (revert to index/staged version)
            {
                "<leader>gr",
                function()
                    require("gitsigns").reset_hunk()
                end,
                desc = "[g]it [r]eset Hunk",
            },
            -- Discard ALL changes in the buffer (revert entire file to index/staged version)
            {
                "<leader>gR",
                function()
                    require("gitsigns").reset_buffer()
                end,
                desc = "[g]it [R]eset Buffer",
            },
            -- Toggle stage state for the current hunk (stage if unstaged, unstage if staged).
            {
                "<leader>ga",
                function()
                    require("gitsigns").stage_hunk()
                end,
                desc = "[g]it stage/unstage Hunk",
            },
            -- Open a vim split diff comparing the current buffer against HEAD (last commit)
            {
                "<leader>gD",
                function()
                    vim.cmd("Gitsigns diffthis HEAD")
                end,
                desc = "[d]iff HEAD",
            },
            -- Stage all changes in the buffer (git add the entire file)
            {
                "<leader>gA",
                function()
                    require("gitsigns").stage_buffer()
                end,
                desc = "[g]it Stage [A]ll (Buffer)",
            },
        },
    },
    {
        "esmuellert/codediff.nvim",
        cmd = "CodeDiff",
        opts = {
            diff = {
                compute_moves = true, -- show moved lines similar to vscode
            },
            explorer = {
                flatten_dirs = false,
                -- `+N -N` per file, per folder, and totalled on the group headers
                -- ("Changes (12 · +340 -87)"). The point is triage: on a merge-base
                -- diff, which entries are real work and which are one-liners.
                --
                -- count_untracked reads each untracked file to count its lines --
                -- worth it because `untracked = "all"` is the default, so they are
                -- already listed and would otherwise be the only blank rows.
                -- max_untracked_bytes caps that at 1MB per file.
                line_stats = {
                    enabled = true,
                    count_untracked = true,
                },
            },
            history = {
                -- Absolute over the default "%ar" ("3 days ago"): history is where
                -- you go to line a change up against something else, and relative
                -- dates cannot be compared to a date from anywhere outside nvim.
                date_format = "%Y-%m-%d",
            },
            keymaps = {
                view = {
                    align_move = "gm", -- default
                },
            },
        },
        keys = {
            {
                "<leader>dd",
                "<cmd>CodeDiff<cr>",
                desc = "[d]iff (toggle)",
            },
            {
                "<leader>dh",
                "<cmd>CodeDiff history<cr>",
                desc = "[h]istory (all files)",
            },
            {
                "<leader>d.",
                "<cmd>CodeDiff history %<cr>",
                desc = "[.] Current file history",
            },
            {
                "<leader>df",
                "<cmd>CodeDiff file HEAD<cr>",
                desc = "[f]ile diff vs last commit",
            },
            -- Index vs HEAD -- what a commit right now would actually contain.
            -- `gS` inside the explorer toggles between staged and unstaged, so
            -- this is an entry point rather than a separate mode.
            {
                "<leader>ds",
                "<cmd>CodeDiff --staged<cr>",
                desc = "[s]taged diff (index vs HEAD)",
            },
            -- PR-like merge-base diff: only changes introduced since branching from origin/main
            {
                "<leader>dm",
                "<cmd>CodeDiff origin/main...HEAD<cr>",
                desc = "[m]erge-base diff vs origin/main",
            },
            -- Compare HEAD against any branch you type (prompts for branch name)
            {
                "<leader>dM",
                function()
                    local branch = vim.fn.input("Compare with branch: ", "origin/")
                    if branch ~= "" and branch ~= "origin/" then
                        vim.cmd("CodeDiff " .. branch .. "...HEAD")
                    end
                end,
                desc = "[M]erge-base diff vs specific branch",
            },
            -- codediff forces nowrap on render, layout changes and every
            -- Win/BufEnter, all through compat.set_win_local. While the toggle
            -- is on for a tab, that one call is patched to keep wrap on there.
            -- Wrapped long lines push the two sides out of row alignment.
            {
                "<leader>dw",
                function()
                    local compat = require("codediff.core.compat")
                    if not compat._snehilshah_wrap_patch then
                        local set_win_local = compat.set_win_local
                        compat.set_win_local = function(win, opt, val)
                            if opt == "wrap" and val == false and vim.api.nvim_win_is_valid(win) then
                                local tab = vim.api.nvim_win_get_tabpage(win)
                                if vim.t[tab].codediff_wrap then
                                    val = true
                                end
                            end
                            return set_win_local(win, opt, val)
                        end
                        compat._snehilshah_wrap_patch = true
                    end
                    local lifecycle = require("codediff.ui.lifecycle")
                    local tab = vim.api.nvim_get_current_tabpage()
                    local original, modified = lifecycle.get_windows(tab)
                    if not modified or not vim.api.nvim_win_is_valid(modified) then
                        vim.notify("No codediff view in this tab", vim.log.levels.WARN)
                        return
                    end
                    local on = not vim.wo[modified].wrap
                    vim.t[tab].codediff_wrap = on
                    for _, win in ipairs({ original, modified }) do
                        if win and vim.api.nvim_win_is_valid(win) then
                            vim.wo[win][0].wrap = on
                        end
                    end
                end,
                desc = "[w]rap toggle (diff panes)",
            },
        },
    },
    {
        "NeogitOrg/neogit",
        dependencies = {
            "nvim-lua/plenary.nvim",
            "esmuellert/codediff.nvim",
        },
        cmd = "Neogit",
        keys = {
            {
                "<leader>gn",
                "<cmd>Neogit<cr>",
                desc = "Open Neogit",
            },
            {
                "<leader>gc",
                "<cmd>Neogit commit<cr>",
                desc = "[c]ommit",
            },
        },
        opts = {
            integrations = {
                codediff = true,
                fzf_lua = true,
            },
            diff_viewer = "codediff",
            graph_style = vim.g.neovide and "ascii" or "kitty",
            process_spinner = true,
        },
    },
    {
        "linrongbin16/gitlinker.nvim",
        opts = {},
        keys = {
            { "<leader>gy", "<cmd>GitLink<cr>", mode = { "n", "v" }, desc = "Yank git link" },
            {
                "<leader>gY",
                "<cmd>GitLink! blame<cr>",
                mode = { "n", "v" },
                desc = "Open git link",
            },
        },
    },
    -- GitHub itself: issues, PRs, reviews, notifications. Everything runs through
    -- the `gh` CLI, so it reuses the login you already have -- no separate token.
    --
    -- Deliberately not wired into codediff or Neogit; neither exposes a seam for
    -- it. See docs/github.md for what that does and does not cost.
    {
        "pwntester/octo.nvim",
        cmd = "Octo",
        dependencies = {
            "nvim-lua/plenary.nvim",
            "ibhagwan/fzf-lua",
            "nvim-mini/mini.icons", -- mocks nvim-web-devicons
        },
        opts = {
            picker = "fzf-lua",
            -- Bare `:Octo` lists every action, which is the only practical way to
            -- discover a command surface this large without memorising it.
            enable_builtin = true,
            -- Projects v2 is in active use, so ask for it: this pulls the
            -- ProjectV2 timeline fragments into the GraphQL query, and points
            -- bare `Octo card ...` at v2 instead of the deprecated classic API.
            --
            -- Requires `read:project` on the gh token. Left unsuppressed on
            -- purpose -- if the scope ever goes missing, a clear error beats a
            -- timeline that silently fails to parse.
            default_to_projects_v2 = true,
            suppress_missing_scope = { projects_v2 = false },
        },
        keys = {
            -- Nested under the git prefix: this is git-adjacent, and <leader>o is
            -- already taken. `gh` reads as both "git hub" and the CLI's own name.
            { "<leader>gh", "", desc = "+github" },
            { "<leader>ghp", "<cmd>Octo pr list<cr>", desc = "[p]ull requests" },
            { "<leader>ghi", "<cmd>Octo issue list<cr>", desc = "[i]ssues" },
            { "<leader>ghn", "<cmd>Octo notification list<cr>", desc = "[n]otifications" },
            { "<leader>ghc", "<cmd>Octo pr create<cr>", desc = "[c]reate PR" },
            { "<leader>ghI", "<cmd>Octo issue create<cr>", desc = "Create [I]ssue" },
            -- Review mode opens its own tabpage. <leader>ghr on a branch with an
            -- open PR picks it up; inside an Octo PR buffer it reviews that one.
            { "<leader>ghr", "<cmd>Octo review start<cr>", desc = "[r]eview PR" },
            {
                "<leader>ghs",
                function()
                    require("octo.utils").create_base_search_command({
                        include_current_repo = true,
                    })
                end,
                desc = "[s]earch GitHub",
            },
        },
    },
}
