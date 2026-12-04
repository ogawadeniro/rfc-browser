-- RFCBrowser用の選択プロンプト（他のフローティングより前面に表示する）
local M = {}

-- items から1つ選ぶ。cb(choice or nil)
function M.pick(items, opts, cb)
    items = items or {}
    if #items == 0 then
        cb(nil)
        return
    end
    opts = opts or {}

    local cols = vim.o.columns
    local lines = vim.o.lines - vim.o.cmdheight
    local width = math.min(math.max(cols - 8, 30), 60)
    local height = math.min(#items, 12)

    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1

    local parent_win = vim.api.nvim_get_current_win()
    local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        row = math.max(math.floor((lines - height) / 2) - 1, 0),
        col = math.max(math.floor((cols - width) / 2), 0),
        width = width,
        height = height,
        style = "minimal",
        border = "rounded",
        title = " " .. (opts.title or "Select") .. " ",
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
    vim.wo[win].cursorline = true
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"

    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, items)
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

    local function choose(index)
        local value = items[index]
        close()
        cb(value)
    end

    local function move(delta)
        local index = vim.api.nvim_win_get_cursor(win)[1] + delta
        index = math.max(1, math.min(#items, index))
        pcall(vim.api.nvim_win_set_cursor, win, { index, 0 })
    end

    vim.keymap.set("n", "j", function()
        move(1)
    end, { buffer = buf, nowait = true, desc = "RFC: 次を選択" })
    vim.keymap.set("n", "<Down>", function()
        move(1)
    end, { buffer = buf, nowait = true, desc = "RFC: 次を選択" })
    vim.keymap.set("n", "k", function()
        move(-1)
    end, { buffer = buf, nowait = true, desc = "RFC: 前を選択" })
    vim.keymap.set("n", "<Up>", function()
        move(-1)
    end, { buffer = buf, nowait = true, desc = "RFC: 前を選択" })
    vim.keymap.set("n", "<CR>", function()
        choose(vim.api.nvim_win_get_cursor(win)[1])
    end, { buffer = buf, nowait = true, desc = "RFC: 決定" })
    vim.keymap.set("n", "<Esc>", function()
        close()
        cb(nil)
    end, { buffer = buf, nowait = true, desc = "RFC: キャンセル" })
    vim.keymap.set("n", "q", function()
        close()
        cb(nil)
    end, { buffer = buf, nowait = true, desc = "RFC: キャンセル" })

    local selected = opts.selected
    if selected then
        for index, item in ipairs(items) do
            if item == selected then
                pcall(vim.api.nvim_win_set_cursor, win, { index, 0 })
                break
            end
        end
    end
end

return M
