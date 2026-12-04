-- RFCBrowser用の確認プロンプト（他のフローティングより前面に表示する）
local M = {}

-- 確認プロンプトを表示する
-- cb("はい" | "いいえ")
function M.ask(prompt, cb)
    local cols = vim.o.columns
    local lines = vim.o.lines - vim.o.cmdheight
    local width = math.min(math.max(cols - 8, 30), 60)
    local height = 3

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false

    local parent_win = vim.api.nvim_get_current_win()
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        row = math.max(math.floor((lines - height) / 2) - 1, 0),
        col = math.max(math.floor((cols - width) / 2), 0),
        width = width,
        height = height,
        style = "minimal",
        border = "rounded",
        title = " Confirm ",
        title_pos = "center",
        zindex = 200,
    })

    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = false
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"

    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
        prompt,
        "",
        "  y / <CR> はい      n / <Esc> いいえ",
    })
    vim.bo[buf].modifiable = false

    local function close()
        if win and vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, true)
        end
        if buf and vim.api.nvim_buf_is_valid(buf) then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
        if parent_win and vim.api.nvim_win_is_valid(parent_win) then
            pcall(vim.api.nvim_set_current_win, parent_win)
        end
    end

    local function choose(value)
        close()
        cb(value)
    end

    vim.keymap.set("n", "y", function()
        choose("はい")
    end, { buffer = buf, nowait = true, desc = "RFC: はい" })
    vim.keymap.set("n", "<CR>", function()
        choose("はい")
    end, { buffer = buf, nowait = true, desc = "RFC: はい" })
    vim.keymap.set("n", "n", function()
        choose("いいえ")
    end, { buffer = buf, nowait = true, desc = "RFC: いいえ" })
    vim.keymap.set("n", "<Esc>", function()
        choose("いいえ")
    end, { buffer = buf, nowait = true, desc = "RFC: いいえ" })
end

return M
