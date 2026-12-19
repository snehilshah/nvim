return {
    "romgrk/barbar.nvim",
    branch = "master", -- Neovim 0.13 BufModifiedSet fix (a4bef5b) not in a tagged release yet
    dependencies = {
        "nvim-mini/mini.icons",
    },
    init = function()
        vim.g.barbar_auto_setup = false

        local function map(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { silent = true, desc = desc })
        end

        map("<A-,>", "<Cmd>BufferPrevious<CR>", "Previous buffer")
        map("<A-.>", "<Cmd>BufferNext<CR>", "Next buffer")

        map("<A-S-,>", "<Cmd>BufferMovePrevious<CR>", "Move buffer left")
        map("<A-S-.>", "<Cmd>BufferMoveNext<CR>", "Move buffer right")

        map("<A-p>", "<Cmd>BufferPin<CR>", "Pin buffer")
        map("<A-c>", require("tabpages").close_buffer, "Close editing buffer")
        map("<C-p>", "<Cmd>BufferPick<CR>", "Pick buffer")
        map("<leader>br", "<Cmd>BufferRestore<CR>", "Restore last closed buffer")
    end,
    opts = {
        animation = true,
        -- A single buffer is already identified by the statusline; save the row.
        auto_hide = 0,
        -- The statusline shows a clearer workspace label and tabpage count.
        tabpages = false,
        -- Return to the buffer used before the one being closed.
        focus_on_close = "previous",
        -- Parent directories are needed to distinguish duplicate filenames.
        hide = { extensions = false, inactive = false },
        no_name_title = "New",
        icons = {
            buffer_index = false,
            button = "",
            diagnostics = {
                [vim.diagnostic.severity.ERROR] = { enabled = true, icon = " " },
                [vim.diagnostic.severity.WARN] = { enabled = true, icon = " " },
            },
            preset = "default",
            -- separator = { left = "▎", right = "" },
            -- If true, add an additional separator at the end of the buffer list
            separator_at_end = true,
            -- Configure the icons on the bufferline when modified or pinned.
            -- Supports all the base icon options.
            modified = { button = "●" },
            pinned = { button = "", filename = true },
            -- Configure the icons on the bufferline based on the visibility of a buffer.
            -- Supports all the base icon options, plus `modified` and `pinned`.
            alternate = { filetype = { enabled = false } },
            current = { buffer_index = false },
            inactive = { buffer_index = false, button = false },
            visible = { modified = { buffer_number = false } },
        },
        maximum_length = 25, -- Sets the maximum buffer name length.
        -- dadbod's sidebar and result buffers are listed for a moment while opening.
        exclude_ft = { "dbui", "dbout", "mongosh" },
        exclude_name = { "dbui" },
    },
    -- In a codediff tab, show the diffed file instead of the buffer list. The
    -- expression is re-evaluated on redraw, so it follows file switches;
    -- barbar re-renders its own tabline on TabEnter when you leave.
    config = function(_, opts)
        require("barbar").setup(opts)

        local render = require("barbar.ui.render")
        local set_tabline = render.set_tabline
        render.set_tabline = function(s)
            if s and package.loaded["codediff.ui.lifecycle"] and require("codediff.api").get_session() then
                s = "%!v:lua.require'tabpages'.codediff_tabline()"
            end
            return set_tabline(s)
        end
    end,
}
