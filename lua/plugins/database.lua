return {
    "kristijanhusak/vim-dadbod-ui",
    dependencies = {
        { "tpope/vim-dadbod", lazy = true },
        { "kristijanhusak/vim-dadbod-completion", ft = { "sql", "mysql", "plpgsql" }, lazy = true },
    },
    cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection", "DBUIFindBuffer" },
    keys = {
        { "<leader>db", "<cmd>DBUIToggle<CR>", desc = "[D]ata[b]ase UI toggle" },
        { "<leader>Da", "<cmd>DBUIAddConnection<CR>", desc = "[D]atabase [A]dd connection" },
        { "<leader>Df", "<cmd>DBUIFindBuffer<CR>", desc = "[D]atabase [F]ind buffer" },
    },
    init = function()
        vim.g.db_ui_use_nerd_fonts = 1
        vim.g.db_ui_show_database_icon = 1
        vim.g.db_ui_force_echo_notifications = 1
        vim.g.db_ui_win_position = "left"
        vim.g.db_ui_winwidth = 40

        -- Query buffers default to a folder under /tmp, where tsc's file watcher
        -- hits other users' private folders (EACCES). The folder is set up as a
        -- JavaScript project for completion (dbmongo.setup_project).
        vim.g.db_ui_tmp_query_location = vim.fn.stdpath("data") .. "/db_ui/tmp"

        -- Same names as dadbod-ui's default, plus .js on JavaScript (MongoDB)
        -- queries so the TypeScript project includes them.
        vim.g.Db_ui_buffer_name_generator = function(opts)
            local suffix = opts.table ~= "" and opts.table .. "-" .. opts.label or "query"
            local name = vim.fn["db_ui#utils#slug"](suffix) .. "-" .. os.date("%Y-%m-%d-%H-%M-%S")
            return opts.filetype == "javascript" and name .. ".js" or name
        end

        -- dadbod-ui only defines MongoDB helpers for mongodb://, so List opens
        -- an empty buffer for mongodb+srv:// (Atlas) connections.
        vim.g.db_ui_table_helpers = { ["mongodb+srv"] = { List = "{table}.find()" } }

        -- dadbod pipes MongoDB queries into an interactive mongosh, which echoes
        -- its prompt and prints shell syntax (ObjectId('…'), Long('5')). This
        -- adapter runs the query with --eval instead and prints the value of the
        -- last expression as relaxed Extended JSON (cursors paged by dbmongo.wrap).
        -- Everything else is dadbod's.
        vim.cmd([[
            function! MongoshJson_input(url, in) abort
              " dadbod checks a connection with an empty query, and builds that
              " command before it writes the query file.
              let script = filereadable(a:in) ? join(readfile(a:in), "\n") : ''
              let script = script =~# '\S' ? v:lua.require'dbmongo'.wrap(script) : 'null'
              return db#adapter#mongodb#interactive(a:url)
                    \ + ['--quiet', '--json=relaxed', '--eval', script]
            endfunction
            function! MongoshJson_canonicalize(...) abort
              return call('db#adapter#mongodb#canonicalize', a:000)
            endfunction
            function! MongoshJson_input_extension(...) abort
              return call('db#adapter#mongodb#input_extension', a:000)
            endfunction
            function! MongoshJson_output_extension(...) abort
              return call('db#adapter#mongodb#output_extension', a:000)
            endfunction
            function! MongoshJson_interactive(...) abort
              return call('db#adapter#mongodb#interactive', a:000)
            endfunction
            function! MongoshJson_tables(...) abort
              return call('db#adapter#mongodb#tables', a:000)
            endfunction
            function! MongoshJson_complete_database(...) abort
              return call('db#adapter#mongodb#complete_database', a:000)
            endfunction
            function! MongoshJson_complete_opaque(...) abort
              return call('db#adapter#mongodb#complete_opaque', a:000)
            endfunction
        ]])
        vim.g.db_adapter_mongodb = "MongoshJson_"
        vim.g["db_adapter_mongodb#srv"] = "MongoshJson_"

        -- dadbod saves MongoDB results as temp *.json files. Give them their own
        -- filetype (no jsonls) and redraw them like Compass once loaded.
        local tmpdir = vim.fn.fnamemodify(vim.fn.tempname(), ":h")
        vim.filetype.add({ pattern = { [vim.pesc(tmpdir) .. "/.*%.json"] = "mongosh" } })
        vim.api.nvim_create_autocmd("FileType", {
            desc = "Show MongoDB results like Compass",
            pattern = "mongosh",
            callback = function(ev)
                vim.schedule(function()
                    if vim.api.nvim_buf_is_valid(ev.buf) then
                        require("dbmongo").render(ev.buf)
                    end
                end)
                local function map(lhs, fn, desc)
                    vim.keymap.set("n", lhs, function()
                        fn(ev.buf)
                    end, { buffer = ev.buf, desc = desc })
                end
                map("<leader>jq", require("dbmongo").jq, "Filter result with jq")
                map("<leader>jy", require("dbmongo").yank, "Copy result JSON")
            end,
        })

        -- Results open in the preview window at the bottom; show them to the
        -- right of the query instead.
        vim.api.nvim_create_autocmd("FileType", {
            desc = "Open dadbod results on the right",
            pattern = { "mongosh", "dbout" },
            callback = function(ev)
                vim.schedule(function()
                    for _, win in ipairs(vim.fn.win_findbuf(ev.buf)) do
                        if vim.wo[win].previewwindow then
                            vim.fn.win_execute(win, "wincmd L")
                            vim.api.nvim_win_resize(win, math.floor(vim.o.columns * 0.45), -1, {})
                            -- Keep its width when the sidebar opens or closes.
                            vim.wo[win].winfixwidth = true
                        end
                    end
                end)
            end,
        })

        -- <leader>b toggles the sidebar from database windows, like codediff's explorer.
        -- Query buffers are marked (b:dbui_db_key_name) right after their
        -- filetype is set, hence the schedule.
        vim.api.nvim_create_autocmd("FileType", {
            desc = "Set up dadbod query, result and sidebar buffers",
            callback = function(ev)
                vim.schedule(function()
                    if not vim.api.nvim_buf_is_valid(ev.buf) then
                        return
                    end
                    local db_key = vim.b[ev.buf].dbui_db_key_name
                    if db_key or vim.tbl_contains({ "dbui", "dbout", "mongosh" }, ev.match) then
                        vim.keymap.set(
                            "n",
                            "<leader>b",
                            "<cmd>DBUIToggle<CR>",
                            { buffer = ev.buf, nowait = true, desc = "Toggle database sidebar" }
                        )
                    end
                    if db_key and ev.match == "javascript" then
                        require("dbmongo").attach(ev.buf, db_key)
                    end
                end)
            end,
        })

        vim.g.db_ui_icons = {
            expanded = {
                db = "▾ ",
                buffers = "▾ ",
                saved_queries = "▾ ",
                schemas = "▾ ",
                schema = "▾ ",
                tables = "▾ ",
                table = "▾ ",
            },
            collapsed = {
                db = "▸ ",
                buffers = "▸ ",
                saved_queries = "▸ ",
                schemas = "▸ ",
                schema = "▸ ",
                tables = "▸ ",
                table = "▸ ",
            },
            new_query = "󰓰",
            tables = "󰓫",
            buffers = "󰽙",
            add_connection = "󱘖",
        }
    end,
    config = function()
        local dbmongo = require("dbmongo")
        dbmongo.setup_project(vim.g.db_ui_tmp_query_location)
        -- Start the TypeScript server for queries while you pick a collection.
        vim.api.nvim_create_autocmd("User", {
            desc = "Start the TypeScript server for MongoDB queries",
            pattern = "DBUIOpened",
            callback = dbmongo.warmup,
        })
        vim.api.nvim_create_user_command("MongoFields", function(cmd)
            dbmongo.refresh(cmd.fargs)
        end, {
            nargs = "*",
            complete = dbmongo.complete_collections,
            desc = "Resample MongoDB field names",
        })

        -- Highlight groups for dadbod-ui (customize colors here)
        local hl = vim.api.nvim_set_hl

        -- DBUI drawer (sidebar tree)
        hl(0, "dbui_tables", { link = "Keyword" })
        hl(0, "dbui_connection_ok", { link = "DiffAdd" })
        hl(0, "dbui_connection_error", { link = "DiffDelete" })
        hl(0, "dbui_saved_query", { link = "Identifier" })
        hl(0, "dbui_databases", { link = "Title" })
        hl(0, "dbui_schemas", { link = "Statement" })
        hl(0, "dbui_buffers", { link = "Special" })

        -- Query result buffer (dbout)
        hl(0, "dbout_header", { link = "Title" })
        hl(0, "dbout_separator", { link = "NonText" })
        hl(0, "dbout_null", { link = "Comment" })

        -- Notification highlights
        hl(0, "NotificationTitle", { link = "Title" })
        hl(0, "NotificationBody", { link = "Normal" })
    end,
}
