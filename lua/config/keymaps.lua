-- Remap for dealing with word wrap and adding jumps to the jumplist.
vim.keymap.set("n", "j", [[(v:count > 1 ? 'm`' . v:count : 'g') . 'j']], { expr = true })
vim.keymap.set("n", "k", [[(v:count > 1 ? 'm`' . v:count : 'g') . 'k']], { expr = true })

-- Keeping the cursor centered.
vim.keymap.set("n", "<C-d>", "<C-d>zz", { desc = "Scroll downwards" })
vim.keymap.set("n", "<C-u>", "<C-u>zz", { desc = "Scroll upwards" })
vim.keymap.set("n", "n", "nzzzv", { desc = "Next result" })
vim.keymap.set("n", "N", "Nzzzv", { desc = "Previous result" })
vim.keymap.set("n", "*", "*zzzv", { desc = "Search Word (centered)" })
vim.keymap.set("n", "#", "#zzzv", { desc = "Search Word Back (centered)" })
vim.keymap.set("n", "g*", "g*zz", { desc = "Search Partial (centered)" })
vim.keymap.set("n", "g#", "g#zz", { desc = "Search Partial Back (centered)" })

-- better indenting
vim.keymap.set("v", "<", "<gv", { desc = "Indent Left" })
vim.keymap.set("v", ">", ">gv", { desc = "Indent Right" })

-- Switch between windows.
vim.keymap.set("n", "<C-h>", "<C-w>h", { desc = "Move to the left window", remap = true })
vim.keymap.set("n", "<C-j>", "<C-w>j", { desc = "Move to the bottom window", remap = true })
vim.keymap.set("n", "<C-k>", "<C-w>k", { desc = "Move to the top window", remap = true })
vim.keymap.set("n", "<C-l>", "<C-w>l", { desc = "Move to the right window", remap = true })

-- Escape and save changes.
vim.keymap.set(
    { "s", "i", "n", "v" },
    "<C-s>",
    "<esc>:w<cr>",
    { desc = "Exit insert mode and save changes" }
)
vim.keymap.set({ "s", "i", "n", "v" }, "<C-S-s>", function()
    vim.g.skip_formatting = true
    return "<esc>:w<cr>"
end, { desc = "Exit insert mode and save changes (without formatting)", expr = true })

-- Quickly go to the end of the line while in insert mode.
vim.keymap.set({ "i", "c" }, "<C-l>", "<C-o>A", { desc = "Go to the end of the line" })

-- Move to start/end of line in normal modes
vim.keymap.set({ "n", "x", "o" }, "H", "^", { desc = "Start of Line" })
vim.keymap.set({ "n", "x", "o" }, "L", "g_", { desc = "End of Line" })

-- Get highlighted line numbers in visual mode
vim.keymap.set(
    "v",
    "<leader>ln",
    ':lua require("utils").get_highlighted_line_numbers()<CR>',
    { desc = "Copy Line Numbers", silent = true }
)

-- NOTE: [e/]e error/warning jumps are buffer-local in lua/lsp.lua (on LspAttach)
vim.keymap.set(
    "n",
    "<leader>de",
    vim.diagnostic.open_float,
    { desc = "Show diagnostic [E]rror messages" }
)

vim.keymap.set("n", "gX", function()
    local target = vim.fn.expand("<cfile>")
    if target == nil or target == "" then
        vim.notify("No link under cursor", vim.log.levels.WARN)
        return
    end
    vim.ui.open(target)
end, { desc = "Open link under cursor" })

-- Yank diagnostic message under cursor
vim.keymap.set("n", "<leader>dy", function()
    local diagnostics = vim.diagnostic.get(0, { lnum = vim.fn.line(".") - 1 })
    if #diagnostics > 0 then
        local messages = {}
        for _, diag in ipairs(diagnostics) do
            table.insert(messages, diag.message)
        end
        local full_message = table.concat(messages, "\n")
        vim.fn.setreg("+", full_message)
        vim.fn.setreg('"', full_message)
        vim.notify("Diagnostic message(s) yanked to clipboard", vim.log.levels.INFO)
    else
        vim.notify("No diagnostic message on this line", vim.log.levels.WARN)
    end
end, { desc = "[D]iagnostic [Y]ank message" })

-- Focus any floating window (moved off <C-w>f to keep builtin split-open-file).
vim.keymap.set("n", "<leader>wf", function()
    local wins = vim.api.nvim_list_wins()
    for _, win in ipairs(wins) do
        local config = vim.api.nvim_win_get_config(win)
        if config.relative ~= "" then -- This is a floating window
            vim.api.nvim_set_current_win(win)
            break
        end
    end
end, { desc = "Focus floating [W]indow" })

vim.keymap.set("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal mode" })

-- Delete/change without clobbering the clipboard (x stays a real "cut").
-- Note: `s` is owned by mini.surround, so it is intentionally not remapped here.
vim.keymap.set({ "n", "x" }, "d", '"_d', { desc = "Delete without copying to clipboard" })
vim.keymap.set(
    { "n", "x" },
    "D",
    '"_D',
    { desc = "Delete to end of line without copying to clipboard" }
)
vim.keymap.set({ "n", "x" }, "c", '"_c', { desc = "Change without copying to clipboard" })
vim.keymap.set(
    { "n", "x" },
    "C",
    '"_C',
    { desc = "Change to end of line without copying to clipboard" }
)

vim.keymap.set("n", "<leader>cp", function()
    require("utils").copyFilePathAndLineNumber()
end, { desc = "Copy file path with line number" })

-- Enter the regular command line when pressing q: instead of opening the command-line window.
vim.keymap.set({ "n", "v" }, "q:", ":", { desc = "Enter command line (q:)" })

-- Also handle q: if a special buffer bypasses the keymap and opens the command-line window.
vim.api.nvim_create_autocmd("CmdwinEnter", {
    group = vim.api.nvim_create_augroup("snehilshah/disable_cmdwin", { clear = true }),
    callback = function()
        if vim.fn.getcmdwintype() ~= ":" then
            return
        end

        vim.cmd("quit")
        vim.schedule(function()
            vim.api.nvim_feedkeys(":", "n", false)
        end)
    end,
    desc = "Use regular command line instead of command-line window",
})

-- Poweful <esc>.
vim.keymap.set({ "i", "s", "n" }, "<esc>", function()
    vim.cmd("noh")
    if vim.fn.mode() == "n" then
        vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)
    end
    return "<esc>"
end, { desc = "Escape, clear hlsearch and multicursors", expr = true })

-- Multicursor: <C-m> toggles a cursor here (Visual: one per line), Q disabled.
-- <C-m> is only distinct from <CR> in terminals with extended keys (Ghostty, not plain tmux).
vim.keymap.set({ "n", "x" }, "<C-m>", "Q", { desc = "Toggle multicursor" })
vim.keymap.set({ "n", "x" }, "Q", "<Nop>")

-- Make U opposite to u.
vim.keymap.set("n", "U", "<C-r>", { desc = "Redo" })

-- resize windows
vim.keymap.set("n", "<C-Right>", "<cmd>vertical resize +2<CR>", { desc = "Increase window width" })
vim.keymap.set("n", "<C-Left>", "<cmd>vertical resize -2<CR>", { desc = "Decrease window width" })
