-- RFCブラウザのトップページ（検索・ブックマーク・閲覧履歴）を表示するモジュール
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local store = require("rfc-browser.core.store")
local index = require("rfc-browser.core.index")

local M = {}

-- トップページの装飾用名前空間
local namespace = vim.api.nvim_create_namespace("rfc-browser-home")

-- バッファごとの表示状態
local states = setmetatable({}, { __mode = "k" })
M.states = states

-- ハイライトグループを定義する
local function define_highlights()
    local groups = {
        RfcBrowserHomeTitle = "Title",
        RfcBrowserHomeSection = "@markup.heading.2",
        RfcBrowserHomeHint = "Comment",
        RfcBrowserHomeNumber = "@markup.link",
    }
    for name, link in pairs(groups) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end
end

define_highlights()

-- 画面サイズからトップページの配置を計算する
local function compute_layout()
    local cols = vim.o.columns
    local lines = math.max(vim.o.lines - vim.o.cmdheight, 8)
    local width = math.min(100, math.max(40, cols - 12))
    local height = math.min(lines - 6, math.max(10, math.floor(lines * 0.7)))
    height = math.max(math.min(height, lines - 2), 5)
    local row = math.max(1, math.floor((lines - height) / 2))
    local col = math.floor((cols - width) / 2)
    return { width = width, height = height, row = row, col = col }
end

-- スクラッチバッファの基本設定
local function set_buffer_options(buf)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "rfc-home"
end

-- フローティングウィンドウの見た目を整える
local function configure_window(win)
    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = true
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"
end

-- 行リストと装飾をバッファへ反映する
-- entry_lines: [行番号] = RFC番号
local function draw(state, lines, marks, entry_lines, title)
    if not vim.api.nvim_buf_is_valid(state.buf) then
        return
    end

    vim.api.nvim_buf_clear_namespace(state.buf, namespace, 0, -1)
    vim.bo[state.buf].modifiable = true
    vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
    vim.bo[state.buf].modifiable = false

    for _, mark in ipairs(marks) do
        pcall(vim.api.nvim_buf_set_extmark, state.buf, namespace, mark.line - 1, mark.col or 0, {
            end_col = mark.end_col,
            hl_group = mark.hl,
            priority = 100,
        })
    end

    state.lines = lines
    state.entry_lines = entry_lines

    if state.win and vim.api.nvim_win_is_valid(state.win) then
        pcall(vim.api.nvim_win_set_config, state.win, {
            title = title or " RFC Browser ",
            title_pos = "center",
        })
        -- 最初のRFCエントリへカーソルを合わせる
        local first = nil
        for line in pairs(entry_lines) do
            if not first or line < first then
                first = line
            end
        end
        pcall(vim.api.nvim_win_set_cursor, state.win, {
            math.min(first or 1, math.max(#lines, 1)),
            0,
        })
    end
end

-- RFCエントリを1行追加する
local function add_entry(state, lines, marks, entry_lines, entry)
    local prefix = ("  RFC %-4d  "):format(entry.number)
    local remain = math.max(state.width - vim.fn.strdisplaywidth(prefix) - 1, 8)
    local title = util.truncate(entry.title or "", remain)
    lines[#lines + 1] = prefix .. title

    -- 番号部分をリンク風に装飾する
    marks[#marks + 1] = {
        line = #lines,
        col = 2,
        end_col = 6 + #tostring(entry.number),
        hl = "RfcBrowserHomeNumber",
    }
    entry_lines[#lines] = entry.number
end

-- トップページを描画する
local function render_home(state)
    local data = store.load()
    local lines, marks, entry_lines = {}, {}, {}

    local function push(text, hl)
        lines[#lines + 1] = text
        if hl then
            marks[#marks + 1] = { line = #lines, col = 0, end_col = #text, hl = hl }
        end
    end

    push("RFC Browser", "RfcBrowserHomeTitle")
    push("")
    push("  検索: / または s  （番号・タイトル）", "RfcBrowserHomeHint")
    state.search_line = #lines
    push("")

    push(("ブックマーク (%d)"):format(#data.bookmarks), "RfcBrowserHomeSection")
    if #data.bookmarks == 0 then
        push("  (まだありません)", "RfcBrowserHomeHint")
    else
        for _, entry in ipairs(data.bookmarks) do
            add_entry(state, lines, marks, entry_lines, entry)
        end
    end
    push("")

    push(("最近開いた RFC (%d)"):format(#data.recent), "RfcBrowserHomeSection")
    if #data.recent == 0 then
        push("  (まだありません)", "RfcBrowserHomeHint")
    else
        for _, entry in ipairs(data.recent) do
            add_entry(state, lines, marks, entry_lines, entry)
        end
    end
    push("")
    push("  <CR> 開く / 検索    q 閉じる", "RfcBrowserHomeHint")

    state.mode = "home"
    draw(state, lines, marks, entry_lines, " RFC Browser ")
end

-- 検索結果を描画する
local function render_results(state)
    local lines, marks, entry_lines = {}, {}, {}

    local function push(text, hl)
        lines[#lines + 1] = text
        if hl then
            marks[#marks + 1] = { line = #lines, col = 0, end_col = #text, hl = hl }
        end
    end

    push(("検索結果: %s  (%d件)"):format(state.query or "", #state.results), "RfcBrowserHomeTitle")
    push("")
    if #state.results == 0 then
        push("  一致する RFC がありません", "RfcBrowserHomeHint")
    else
        for _, entry in ipairs(state.results) do
            add_entry(state, lines, marks, entry_lines, entry)
        end
    end
    push("")
    push("  <CR> 開く    q 戻る    / 再検索", "RfcBrowserHomeHint")

    state.mode = "results"
    draw(state, lines, marks, entry_lines, " Search ")
end

-- 検索プロンプトを開く（定義は後ろで行う）
local start_search

-- 選択中のエントリのRFCを開く
local function open_selected(state)
    if state.mode ~= "home" and state.mode ~= "results" then
        return
    end

    local line = vim.api.nvim_win_get_cursor(state.win)[1]
    local number = state.entry_lines[line]
    if not number then
        -- 検索行で <CR> したら検索を開く
        if state.mode == "home" and state.search_line == line then
            start_search(state)
            return
        end
        util.notify("カーソル位置にRFCがありません", vim.log.levels.INFO)
        return
    end

    -- 読み込みに成功したらトップページを閉じて本文を開く
    require("rfc-browser").open(number, {
        on_before_open = function()
            M.close(state.buf)
        end,
    })
end

-- 検索プロンプトを開く
start_search = function(state)
    if not state.win or not vim.api.nvim_win_is_valid(state.win) then
        return
    end

    vim.ui.input({ prompt = "RFC search: " }, function(input)
        if not input then
            return
        end
        local query = vim.trim(input)
        if query == "" then
            return
        end

        -- 状態が消えていたら何もしない
        if not vim.api.nvim_buf_is_valid(state.buf) or states[state.buf] ~= state then
            return
        end

        state.mode = "searching"
        state.query = query
        draw(state, { "", "  検索中..." }, {}, {}, " Search ")

        index.ensure(function(err, _)
            if not vim.api.nvim_buf_is_valid(state.buf) or states[state.buf] ~= state then
                return
            end
            if err then
                util.notify("インデックスの取得に失敗しました: " .. tostring(err), vim.log.levels.WARN)
                render_home(state)
                return
            end
            state.results = index.search(query, config.options.search_limit)
            render_results(state)
        end)
    end)
end

-- バッファローカルのキーマップを設定する
local function set_keymaps(state)
    local buf = state.buf

    vim.keymap.set("n", "/", function()
        start_search(state)
    end, { buffer = buf, nowait = true, desc = "RFC: 検索" })
    vim.keymap.set("n", "s", function()
        start_search(state)
    end, { buffer = buf, nowait = true, desc = "RFC: 検索" })

    vim.keymap.set("n", "<CR>", function()
        open_selected(state)
    end, { buffer = buf, nowait = true, desc = "RFC: 選択中のRFCを開く" })

    vim.keymap.set("n", "q", function()
        if state.mode == "results" then
            render_home(state)
        else
            M.close(buf)
        end
    end, { buffer = buf, nowait = true, desc = "RFC: 閉じる / 戻る" })
    vim.keymap.set("n", "<Esc>", function()
        if state.mode == "results" then
            render_home(state)
        else
            M.close(buf)
        end
    end, { buffer = buf, nowait = true, desc = "RFC: 閉じる / 戻る" })
end

-- トップページを開く
function M.open()
    -- 本文を表示中なら閉じて、多重表示を防ぐ
    local viewer = require("rfc-browser.ui.viewer")
    for vbuf in pairs(viewer.states) do
        if vim.api.nvim_buf_is_valid(vbuf) then
            pcall(viewer.close, vbuf)
        end
    end

    -- すでに開いていればそのウィンドウへフォーカスする
    for buf, state in pairs(states) do
        if vim.api.nvim_buf_is_valid(buf) and state.win and vim.api.nvim_win_is_valid(state.win) then
            vim.api.nvim_set_current_win(state.win)
            return buf
        end
    end

    local layout = compute_layout()
    local parent_win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_create_buf(false, true)
    local state = {
        buf = buf,
        parent_win = parent_win,
        mode = "home",
        width = layout.width,
        query = nil,
        results = {},
        entry_lines = {},
    }
    states[buf] = state

    set_buffer_options(buf)
    state.win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        row = layout.row,
        col = layout.col,
        width = layout.width,
        height = layout.height,
        style = "minimal",
        border = "rounded",
        title = " RFC Browser ",
        title_pos = "center",
        zindex = 60,
    })
    configure_window(state.win)

    set_keymaps(state)
    render_home(state)
    return buf
end

-- トップページを閉じる
function M.close(buf)
    local state = states[buf]
    if not state then
        if vim.api.nvim_buf_is_valid(buf) then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
        return
    end

    states[buf] = nil
    if state.win and vim.api.nvim_win_is_valid(state.win) then
        pcall(vim.api.nvim_win_close, state.win, true)
    end
    if vim.api.nvim_buf_is_valid(buf) then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
    if state.parent_win and vim.api.nvim_win_is_valid(state.parent_win) then
        pcall(vim.api.nvim_set_current_win, state.parent_win)
    end
end

-- バッファが消えたら状態も片付ける
vim.api.nvim_create_autocmd("BufWipeout", {
    callback = function(event)
        states[event.buf] = nil
    end,
})

return M
