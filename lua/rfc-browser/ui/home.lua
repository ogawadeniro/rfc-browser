-- RFCブラウザのトップページ（検索・ブックマーク・閲覧履歴）を表示するモジュール
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local store = require("rfc-browser.core.store")
local rfc = require("rfc-browser.core.rfc")
local index = require("rfc-browser.core.index")
local fuzzy = require("rfc-browser.core.fuzzy")
local footer_ui = require("rfc-browser.ui.footer")
local help_ui = require("rfc-browser.ui.help")
local z = require("rfc-browser.ui.zindex")

local M = {}

-- トップページの装飾用名前空間
local namespace = vim.api.nvim_create_namespace("rfc-browser-home")
-- 検索窓のフィルターアイコン用名前空間
local filter_namespace = vim.api.nvim_create_namespace("rfc-browser-home-filter")
-- 補完候補ウィンドウ用名前空間
local completion_namespace = vim.api.nvim_create_namespace("rfc-browser-completion")
-- 後で定義する検索結果更新関数
local update_results

-- バッファごとの表示状態
local states = setmetatable({}, { __mode = "k" })
M.states = states

-- 検索プロンプトのアイコン
local PROMPT_ICON = "  "

-- ハイライトグループを定義する
local function define_highlights()
    local groups = {
        RfcBrowserHomeSection = "@markup.heading.2",
        RfcBrowserHomeHint = "Comment",
        RfcBrowserHomeNumber = "@markup.link",
        RfcBrowserHomeMatch = "Search",
        RfcBrowserCacheIcon = "DiagnosticOk",
        RfcBrowserCompletionSelected = "PmenuSel",
    }
    for name, link in pairs(groups) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end
end

define_highlights()

-- フィルターアイコンをタブのアクティブ / 非アクティブ色に合わせる
local function define_filter_icon_highlights()
    require("rfc-browser.ui.tabbar")
    local active = vim.api.nvim_get_hl(0, { name = "RfcBrowserTabActive" })
    local inactive = vim.api.nvim_get_hl(0, { name = "RfcBrowserTabInactive" })
    local active_color = active.bg or active.fg
    local inactive_color = inactive.bg or inactive.fg

    if active_color then
        vim.api.nvim_set_hl(0, "RfcBrowserFilterIconActive", { fg = active_color, default = true })
    else
        vim.api.nvim_set_hl(0, "RfcBrowserFilterIconActive", { link = "Comment", default = true })
    end
    if inactive_color then
        vim.api.nvim_set_hl(0, "RfcBrowserFilterIconInactive", { fg = inactive_color, default = true })
    else
        vim.api.nvim_set_hl(0, "RfcBrowserFilterIconInactive", { link = "Comment", default = true })
    end
end

define_filter_icon_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
    callback = define_filter_icon_highlights,
})

-- 画面サイズから各ゾーンの配置を計算する
local function compute_layout()
    local frame = require("rfc-browser.ui.frame").layout()
    local inner = frame.inner

    local tabbar_row = inner.top
    local top = tabbar_row + 1
    local footer_row = inner.bottom - 1
    local bottom_border = math.max(footer_row - 1, top + 4)
    local max_content = math.max(bottom_border - top - 3, 3)

    local total_width = math.max(inner.width - 2, 4)
    local gap_x = 2
    local search_width = math.floor((total_width - gap_x) * 0.55)
    local lists_width = total_width - gap_x - search_width

    -- 両側の最低幅を確保する
    lists_width = math.max(lists_width, 24)
    search_width = math.max(search_width, 24)
    if lists_width + search_width + gap_x > total_width then
        lists_width = math.floor((total_width - gap_x) / 2)
        search_width = total_width - gap_x - lists_width
    end

    local prompt_height = 1
    -- プロンプト下枠、空行、検索結果上枠の分を空ける
    local results_row = top + prompt_height + 2
    local results_height = math.max(bottom_border - results_row - 1, 1)

    -- ブックマーク下枠、空行、最近開いたRFC上枠の分を空ける
    local bookmarks_height = math.max(math.floor(max_content * 0.4), 1)
    bookmarks_height = math.min(bookmarks_height, math.max(max_content - 1, 1))
    local recent_row = top + bookmarks_height + 2
    local recent_height = math.max(bottom_border - recent_row - 1, 1)

    local left_col = inner.left
    local right_col = left_col + search_width + gap_x

    return {
        top = top,
        prompt = {
            row = top,
            col = left_col,
            width = search_width,
            height = prompt_height,
        },
        prompt_input = {
            row = top + 1,
            col = left_col + 4,
            width = math.max(search_width - 4, 1),
            height = 1,
        },
        results = {
            row = results_row,
            col = left_col,
            width = search_width,
            height = results_height,
        },
        bookmarks = {
            row = top,
            col = right_col,
            width = lists_width,
            height = bookmarks_height,
        },
        recent = {
            row = recent_row,
            col = right_col,
            width = lists_width,
            height = recent_height,
        },
        footer = {
            row = footer_row,
            col = inner.left,
            width = inner.width,
            height = 2,
        },
        -- 最上部のタブバー
        tabbar = {
            row = tabbar_row,
            col = inner.left,
            width = inner.width,
        },
    }
end

-- 一覧用バッファの基本設定
local function init_list_buffer(buf)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "rfc-home-list"
end

-- 検索プロンプト用バッファの基本設定
local function init_prompt_buffer(buf)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].modifiable = true
    vim.bo[buf].filetype = "rfc-home"
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "" })
end

-- 検索プロンプトの外枠バッファ（アイコンも表示する）
local function init_frame_buffer(buf)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { PROMPT_ICON })
    vim.bo[buf].modifiable = false
end

-- フローティングウィンドウの見た目を整える
local function configure_window(win, opts)
    opts = opts or {}
    vim.wo[win].wrap = false
    vim.wo[win].number = false
    vim.wo[win].relativenumber = false
    vim.wo[win].signcolumn = "no"
    vim.wo[win].foldcolumn = "0"
    vim.wo[win].list = false
    vim.wo[win].spell = false
    vim.wo[win].cursorline = opts.cursorline or false
    vim.wo[win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"
end

-- フローティングウィンドウを開く
local function open_window(buf, cfg, opts)
    opts = opts or {}
    local win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = cfg.row,
        col = cfg.col,
        width = cfg.width,
        height = cfg.height,
        style = "minimal",
        border = opts.border == false and "none" or "rounded",
        focusable = opts.focusable ~= false,
        title = opts.title,
        title_pos = opts.title and "center" or nil,
        zindex = opts.zindex or z.CONTENT,
    })
    configure_window(win, { cursorline = opts.cursorline })
    return win
end

-- バッファへ行を書き込む
local function set_lines(buf, lines)
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
end

-- extmark を適用する
local function apply_marks(buf, marks)
    vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
    for _, mark in ipairs(marks) do
        local opts = { priority = mark.priority or 100 }
        if mark.virt_text then
            opts.virt_text = mark.virt_text
            opts.virt_text_pos = mark.virt_text_pos
        else
            opts.end_col = mark.end_col
            opts.hl_group = mark.hl
        end
        pcall(vim.api.nvim_buf_set_extmark, buf, namespace, mark.line - 1, mark.col or 0, opts)
    end
end

-- エントリ一覧を描画する
local function render_entries(buf, win, entries, lines_map, width, empty_text)
    local lines, marks = {}, {}
    for key in pairs(lines_map) do
        lines_map[key] = nil
    end

    if #entries == 0 then
        lines[1] = "  " .. (empty_text or "(none yet)")
        marks[1] = { line = 1, col = 0, end_col = #lines[1], hl = "RfcBrowserHomeHint" }
    else
        for _, entry in ipairs(entries) do
            local cached = rfc.has_body_cache_for(entry.number)
            local icon = cached and "󰆓 " or "  "
            local prefix = icon .. ("RFC %-4d  "):format(entry.number)
            local indent = vim.fn.strdisplaywidth(prefix)
            -- 長いタイトルは折り返し、継続行はタイトル開始位置に揃える
            local chunks = util.wrap_text(entry.title or "", math.max(width - indent, 1))
            for i, chunk in ipairs(chunks) do
                local line = (i == 1) and (prefix .. chunk.text)
                    or (string.rep(" ", indent) .. chunk.text)
                lines[#lines + 1] = line
                if i == 1 then
                    if cached then
                        marks[#marks + 1] = {
                            line = #lines,
                            col = 0,
                            end_col = #"󰆓",
                            hl = "RfcBrowserCacheIcon",
                        }
                    end
                    marks[#marks + 1] = {
                        line = #lines,
                        col = 2,
                        end_col = 6 + #tostring(entry.number),
                        hl = "RfcBrowserHomeNumber",
                    }
                end
                lines_map[#lines] = entry.number
            end
        end
    end

    set_lines(buf, lines)
    apply_marks(buf, marks)

    if win and vim.api.nvim_win_is_valid(win) then
        local cursor = vim.api.nvim_win_get_cursor(win)[1]
        pcall(vim.api.nvim_win_set_cursor, win, {
            math.min(math.max(cursor, 1), math.max(#lines, 1)),
            0,
        })
    end
end

-- ブックマークの一覧を描画する
local function render_bookmarks(state)
    if not state.bookmarks_buf or not vim.api.nvim_buf_is_valid(state.bookmarks_buf) then
        return
    end
    local width = state.layout.bookmarks.width - 2
    render_entries(
        state.bookmarks_buf,
        state.bookmarks_win,
        store.bookmarks(),
        state.bookmark_lines,
        width,
        "(none yet)"
    )
end

-- 最近開いたRFCの一覧を描画する
local function render_recent(state)
    if not state.recent_buf or not vim.api.nvim_buf_is_valid(state.recent_buf) then
        return
    end
    local width = state.layout.recent.width - 2
    render_entries(
        state.recent_buf,
        state.recent_win,
        store.recent(),
        state.recent_lines,
        width,
        "(none yet)"
    )
end

-- 現在のフォーカスに合わせてフッターを更新する
local function update_footer(state)
    if not state or not state.footer then
        return
    end

    local win = vim.api.nvim_get_current_win()
    local context = win == state.prompt_win and "prompt"
        or win == state.bookmarks_win and "remove"
        or win == state.recent_win and "add"
        or "list"
    local first = footer_ui.items({ "help", "next_window", "tab_next", "close_all" })
    local names = { "filters", "follow" }
    if win == state.bookmarks_win or win == state.recent_win then
        names[#names + 1] = "bookmark"
        names[#names + 1] = "cache"
    end
    local second = footer_ui.items(names, context)
    footer_ui.set_rows(state.footer, { first, second })
end

-- 行指向の貼り付けなどで複数行になったプロンプトを1行に戻す
local function normalize_prompt(state)
    if not state or not state.prompt_buf or not vim.api.nvim_buf_is_valid(state.prompt_buf) then
        return
    end
    local lines = vim.api.nvim_buf_get_lines(state.prompt_buf, 0, -1, false)
    if #lines == 0 then
        vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { "" })
        return
    end
    if #lines == 1 then
        return
    end
    local joined = table.concat(lines, " ")
    vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { joined })
    local win = vim.fn.bufwinid(state.prompt_buf)
    if win ~= -1 then
        pcall(vim.api.nvim_win_set_cursor, win, { 1, math.max(#joined - 1, 0) })
    end
end

-- プロンプトに入力された検索語を取り出す
local function get_query(state)
    local line = vim.api.nvim_buf_get_lines(state.prompt_buf, 0, 1, false)[1] or ""
    return vim.trim(line)
end

-- メタデータ検索の補完設定
local COMPLETION_FIELDS = {
    author = { min = 1, limit = 200 },
    authors = { min = 1, limit = 200 },
    area = { min = 0, limit = 200 },
    wg = { min = 0, limit = 200 },
    doi = { min = 3, limit = 100 },
}

-- カーソル前のメタデータ接頭辞を解析する
local function completion_context(line, col)
    local before = line:sub(1, col)

    -- 引用符内の空白はトークンの区切りにしない
    local token_start = 1
    local in_quote = false
    for i = 1, #before do
        local c = before:sub(i, i)
        if c == '"' then
            in_quote = not in_quote
        elseif not in_quote and c:match("%s") then
            token_start = i + 1
        end
    end
    local token = before:sub(token_start)
    local name, value = token:match("^([%a][%w_-]*):(.*)$")
    if not name then
        return nil
    end
    name = name:lower()
    local options = COMPLETION_FIELDS[name]
    if not options then
        return nil
    end

    local start_col = token_start + #name + 1
    local match_value = value
    local quoted = false
    if match_value:sub(1, 1) == '"' then
        quoted = true
        match_value = match_value:sub(2)
        start_col = start_col + 1
    end
    return {
        field = name,
        value = match_value,
        start_col = start_col,
        quoted = quoted,
        options = options,
    }
end

-- 候補が入力値に前方一致するか（空白区切りの各語も見る）
local function matches_completion(candidate, needle)
    if needle == "" then
        return true
    end
    local lower = candidate:lower()
    if lower:sub(1, #needle) == needle then
        return true
    end
    for word in lower:gmatch("[^%s,;]+") do
        if word:sub(1, #needle) == needle then
            return true
        end
    end
    return false
end

-- 補完候補を組み立てる
local function completion_candidates(field, value, quoted, options)
    if #value < options.min then
        return {}
    end
    local needle = value:lower()
    local items = {}
    for _, candidate in ipairs(index.field_values(field)) do
        if matches_completion(candidate, needle) then
            local label = candidate
            if quoted then
                label = label .. '"'
            elseif label:find("%s") then
                label = '"' .. label .. '"'
            end
            items[#items + 1] = label
            if #items >= options.limit then
                break
            end
        end
    end
    return items
end

-- 補完情報を返す（テスト用にも使う）
local function completion_for(line, col)
    local context = completion_context(line, col)
    if not context then
        return nil
    end
    local items = completion_candidates(
        context.field,
        context.value,
        context.quoted,
        context.options
    )
    if #items == 0 then
        return nil
    end
    return {
        field = context.field,
        value = context.value,
        start_col = context.start_col,
        items = items,
    }
end

-- 補完候補ウィンドウを閉じる
local function close_completion(state)
    local comp = state and state.completion
    if not comp then
        return
    end
    if comp.win and vim.api.nvim_win_is_valid(comp.win) then
        pcall(vim.api.nvim_win_close, comp.win, true)
    end
    if comp.buf and vim.api.nvim_buf_is_valid(comp.buf) then
        pcall(vim.api.nvim_buf_delete, comp.buf, { force = true })
    end
    state.completion = nil
end

-- 補完候補ウィンドウが表示中か
local function completion_visible(state)
    local comp = state and state.completion
    return comp ~= nil and comp.win ~= nil and vim.api.nvim_win_is_valid(comp.win)
end

-- 補完候補ウィンドウを描画する
local function render_completion(state)
    local comp = state.completion
    if not comp or #comp.items == 0 then
        close_completion(state)
        return
    end

    local max_height = 10
    local height = math.min(#comp.items, max_height)
    if comp.index > comp.offset + height then
        comp.offset = comp.index - height
    end
    if comp.index <= comp.offset then
        comp.offset = comp.index - 1
    end

    local lines = {}
    for i = comp.offset + 1, math.min(comp.offset + height, #comp.items) do
        lines[#lines + 1] = comp.items[i]
    end

    local max_width = 0
    for _, item in ipairs(comp.items) do
        max_width = math.max(max_width, vim.fn.strdisplaywidth(item))
    end
    local col = state.layout.prompt_input.col
    local width = math.min(
        math.max(max_width + 2, 20),
        math.max(vim.o.columns - col - 2, 20)
    )
    local row = state.layout.results.row

    if not completion_visible(state) then
        local buf = vim.api.nvim_create_buf(false, true)
        vim.bo[buf].buftype = "nofile"
        vim.bo[buf].bufhidden = "wipe"
        vim.bo[buf].swapfile = false
        vim.bo[buf].undolevels = -1
        vim.bo[buf].filetype = "rfc-completion"
        comp.buf = buf
        comp.win = vim.api.nvim_open_win(buf, false, {
            relative = "editor",
            row = row,
            col = col,
            width = width,
            height = height,
            style = "minimal",
            border = "rounded",
            title = " Completion ",
            title_pos = "center",
            focusable = false,
            zindex = z.MODAL,
        })
        vim.wo[comp.win].wrap = false
        vim.wo[comp.win].number = false
        vim.wo[comp.win].relativenumber = false
        vim.wo[comp.win].signcolumn = "no"
        vim.wo[comp.win].foldcolumn = "0"
        vim.wo[comp.win].list = false
        vim.wo[comp.win].spell = false
        vim.wo[comp.win].cursorline = false
        vim.wo[comp.win].winhighlight = "Normal:NormalFloat,FloatBorder:FloatBorder,FloatTitle:Title"
    else
        pcall(vim.api.nvim_win_set_config, comp.win, {
            relative = "editor",
            row = row,
            col = col,
            width = width,
            height = height,
            title = " Completion ",
            title_pos = "center",
        })
    end

    vim.bo[comp.buf].modifiable = true
    vim.api.nvim_buf_set_lines(comp.buf, 0, -1, false, lines)
    vim.bo[comp.buf].modifiable = false
    vim.api.nvim_buf_clear_namespace(comp.buf, completion_namespace, 0, -1)
    pcall(vim.api.nvim_buf_set_extmark, comp.buf, completion_namespace, comp.index - comp.offset - 1, 0, {
        line_hl_group = "RfcBrowserCompletionSelected",
        priority = 20,
    })
end

-- 入力中のメタデータ接頭辞に合わせて補完候補を出す
local function update_completion(state, force)
    if not state or not state.active then
        close_completion(state)
        return
    end
    local win = state.prompt_win
    if not win or not vim.api.nvim_win_is_valid(win) then
        close_completion(state)
        return
    end
    if not force then
        if vim.api.nvim_get_current_win() ~= win then
            close_completion(state)
            return
        end
        if vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" then
            close_completion(state)
            return
        end
    end
    if state.suppress_completion then
        state.suppress_completion = false
        close_completion(state)
        return
    end

    local cursor = vim.api.nvim_win_get_cursor(win)
    local line = vim.api.nvim_buf_get_lines(state.prompt_buf, 0, 1, false)[1] or ""
    local info = completion_for(line, cursor[2])
    if not info then
        close_completion(state)
        return
    end

    local comp = state.completion
    if not comp then
        comp = { index = 1, offset = 0 }
        state.completion = comp
    end
    local key = table.concat({ info.field, tostring(info.start_col), info.value }, "\0")
    if comp.key ~= key then
        comp.index = 1
        comp.offset = 0
        comp.key = key
    end
    comp.items = info.items
    comp.start_col = info.start_col
    comp.field = info.field
    comp.value = info.value
    if comp.index > #comp.items then
        comp.index = 1
    end
    render_completion(state)
end

-- 補完候補の選択を移動する
local function move_completion(state, direction)
    local comp = state.completion
    if not completion_visible(state) or not comp or #comp.items == 0 then
        return false
    end
    comp.index = ((comp.index - 1 + direction) % #comp.items) + 1
    render_completion(state)
    return true
end

-- 選択中の補完候補を確定する
local function accept_completion(state, col)
    local comp = state.completion
    if not completion_visible(state) or not comp then
        return false
    end
    local item = comp.items[comp.index]
    if not item then
        return false
    end

    local win = state.prompt_win
    local cursor = vim.api.nvim_win_get_cursor(win)
    local cursor_col = col or cursor[2]
    local line = vim.api.nvim_buf_get_lines(state.prompt_buf, 0, 1, false)[1] or ""
    local start = comp.start_col - 1
    if start < 0 or start > cursor_col then
        close_completion(state)
        return false
    end

    state.suppress_completion = true
    local new_line = line:sub(1, start) .. item .. line:sub(cursor_col + 1)
    vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { new_line })
    pcall(vim.api.nvim_win_set_cursor, win, { 1, start + #item })
    close_completion(state)
    update_results(state)
    return true
end

-- フィルターが適用されているか
local function filters_active(state)
    local filters = state.filters
    if not filters then
        return false
    end
    return #filters.statuses > 0 or #filters.streams > 0 or filters.hide_obsoleted == true
end

-- 検索窓の右端に出すフィルターアイコン
local function filter_icon(state)
    -- アイコンの形は変えず、色だけで状態を示す
    return "󰈲"
end

-- フィルター状態に応じたハイライトグループ
local function filter_icon_hl(state)
    return filters_active(state) and "RfcBrowserFilterIconActive" or "RfcBrowserFilterIconInactive"
end

-- 検索窓の入力行の右端にフィルターアイコンを表示する
local function update_filter_icon(state)
    local buf = state.prompt_buf
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    vim.api.nvim_buf_clear_namespace(buf, filter_namespace, 0, -1)
    pcall(vim.api.nvim_buf_set_extmark, buf, filter_namespace, 0, 0, {
        virt_text = { { filter_icon(state), filter_icon_hl(state) } },
        virt_text_pos = "right_align",
        priority = 200,
    })
end

-- 日時（ISO文字列または epoch 秒）を YYYY-MM-DD に整形する
local function format_date(value)
    if type(value) == "number" then
        return os.date("%Y-%m-%d", value)
    end
    if type(value) ~= "string" or value == "" then
        return nil
    end
    return value:match("^(%d%d%d%d%-%d%d%-%d%d)")
end

-- 連続するマッチ位置を範囲にまとめる（max_len を超える位置は捨てる）
local function match_ranges(positions, max_len)
    local ranges = {}
    local first, last = nil, nil
    for _, pos in ipairs(positions) do
        if pos <= max_len then
            if first and pos == last + 1 then
                last = pos
            else
                if first then
                    ranges[#ranges + 1] = { first, last }
                end
                first, last = pos, pos
            end
        end
    end
    if first then
        ranges[#ranges + 1] = { first, last }
    end
    return ranges
end

-- 検索結果を更新する
update_results = function(state)
    if not state or not vim.api.nvim_buf_is_valid(state.results_buf) then
        return
    end

    local query = get_query(state)
    if state.last_query ~= query then
        state.index_error = nil
        state.last_query = query
    end
    state.query = query

    local lines, marks = {}, {}
    local entries = {}
    local title = " Search Results "

    local function hint(text)
        lines[#lines + 1] = "  " .. text
        marks[#marks + 1] = {
            line = #lines,
            col = 0,
            end_col = #lines[#lines],
            hl = "RfcBrowserHomeHint",
        }
    end

    for key in pairs(state.result_lines) do
        state.result_lines[key] = nil
    end

    if query == "" then
        hint("Type a search query.")
        hint("Press " .. config.key("filters") .. " key to set up filters.")
        hint("You can specify metadata using the following prefixes.")
        hint("    author: area: wg: doi:")
        hint("e.g.")
        hint("    http semantics")
        hint("    http author:notting")
        local meta = index.metadata()
        local updated = format_date(meta.updated_at)
        local checked = format_date(meta.checked_at)
        if updated or checked then
            lines[#lines + 1] = ""
        end
        if updated then
            hint("Index updated: " .. updated)
        end
        if checked then
            hint("Last checked : " .. checked)
        end
    elseif not index.is_ready() then
        if state.index_error then
            hint("Failed to load the index")
        else
            hint("Loading index...")
            index.ensure(function(err)
                if states[state.buf] ~= state then
                    return
                end
                state.index_error = err
                update_results(state)
            end)
            -- ensure が同期で完了した場合は再帰的に描画済みなので、ここで終える
            if index.is_ready() or state.index_error then
                return
            end
        end
    else
        entries = index.search(query, config.options.search_limit, state.filters)
        state.results = entries
        if #entries == 0 then
            hint("No matching RFCs")
        else
            -- メタデータ接頭辞を除いた、タイトル検索語と番号
            local parts = index.query_parts(query)
            local title_query = table.concat(parts.text, " ")
            local number_query = parts.numbers[1]
            local width = state.layout.results.width - 2
            for _, entry in ipairs(entries) do
                local prefix = ("  RFC %-4d  "):format(entry.number)
                local indent = vim.fn.strdisplaywidth(prefix)
                local title = entry.title or ""

                -- タイトル内のマッチ位置を折り返し前のバイト位置で求める
                local positions = {}
                if title_query ~= "" then
                    positions = fuzzy.query_match_positions(title_query, title)
                end
                local ranges = match_ranges(positions, #title)

                -- 長いタイトルは折り返し、継続行はタイトル開始位置に揃える
                local chunks = util.wrap_text(title, math.max(width - indent, 1))
                for i, chunk in ipairs(chunks) do
                    local line = (i == 1) and (prefix .. chunk.text)
                        or (string.rep(" ", indent) .. chunk.text)
                    lines[#lines + 1] = line
                    local row = #lines

                    if i == 1 then
                        marks[#marks + 1] = {
                            line = row,
                            col = 2,
                            end_col = 6 + #tostring(entry.number),
                            hl = "RfcBrowserHomeNumber",
                        }
                    end

                    -- マッチ範囲を折り返し後の行と桁へ変換する
                    local base = (i == 1) and #prefix or indent
                    local chunk_start = chunk.start_byte
                    local chunk_end = chunk.start_byte + #chunk.text - 1
                    for _, range in ipairs(ranges) do
                        local first = math.max(range[1], chunk_start)
                        local last = math.min(range[2], chunk_end)
                        if first <= last then
                            marks[#marks + 1] = {
                                line = row,
                                col = base + (first - chunk_start),
                                end_col = base + (last - chunk_start + 1),
                                hl = "RfcBrowserHomeMatch",
                                priority = 110,
                            }
                        end
                    end

                    -- 数字クエリはRFC番号の一致部分も強調する
                    if i == 1 and number_query then
                        local number = tostring(entry.number)
                        local count = math.min(#number_query, #number)
                        marks[#marks + 1] = {
                            line = row,
                            col = 6,
                            end_col = 6 + count,
                            hl = "RfcBrowserHomeMatch",
                            priority = 110,
                        }
                    end
                    state.result_lines[row] = entry.number
                end
            end
        end
        title = (" Search Results (%d) "):format(#entries)
    end

    set_lines(state.results_buf, lines)
    apply_marks(state.results_buf, marks)

    if state.results_win and vim.api.nvim_win_is_valid(state.results_win) then
        pcall(vim.api.nvim_win_set_config, state.results_win, {
            title = title,
            title_pos = "center",
        })
        pcall(vim.api.nvim_win_set_cursor, state.results_win, { 1, 0 })
    end

    update_footer(state)
end

-- フィルターウィンドウを開く
local function open_filter_window(state)
    if not index.is_ready() then
        util.notify("Loading the index", vim.log.levels.INFO)
        index.ensure(function(err)
            if not err and states[state.buf] == state then
                open_filter_window(state)
            end
        end)
        return
    end

    require("rfc-browser.ui.filter").open(state.filters, index.statuses(), index.streams(), function(filters)
        if not filters or states[state.buf] ~= state then
            return
        end
        state.filters = filters
        update_filter_icon(state)
        update_results(state)
    end)
end

-- ウィンドウへフォーカスを移す
local function focus_window(state, win, insert)
    if not win or not vim.api.nvim_win_is_valid(win) then
        return
    end
    pcall(vim.cmd, "stopinsert")
    vim.api.nvim_set_current_win(win)
    if insert then
        vim.cmd("startinsert")
    end
    update_footer(state)
end

local function focus_prompt(state)
    focus_window(state, state.prompt_win, false)
    -- ノーマルモードで開くので、挿入開始位置を末尾に合わせる
    if state.prompt_win and vim.api.nvim_win_is_valid(state.prompt_win) then
        local line = vim.api.nvim_buf_get_lines(state.prompt_buf, 0, 1, false)[1] or ""
        pcall(vim.api.nvim_win_set_cursor, state.prompt_win, { 1, math.max(#line - 1, 0) })
    end
end

local function focus_results(state)
    focus_window(state, state.results_win, false)
end

local function focus_bookmarks(state)
    focus_window(state, state.bookmarks_win, false)
end

local function focus_recent(state)
    focus_window(state, state.recent_win, false)
end

-- Tab で次のウィンドウへ移動する
local function cycle(state, direction)
    local order = {}
    for _, win in ipairs({ state.prompt_win, state.results_win, state.bookmarks_win, state.recent_win }) do
        if win and vim.api.nvim_win_is_valid(win) then
            order[#order + 1] = win
        end
    end
    if #order == 0 then
        return
    end

    local current = vim.api.nvim_get_current_win()
    local current_index = 1
    for i, win in ipairs(order) do
        if win == current then
            current_index = i
            break
        end
    end

    local next_index = ((current_index - 1 + direction) % #order) + 1
    local win = order[next_index]
    pcall(vim.cmd, "stopinsert")
    vim.api.nvim_set_current_win(win)
    update_footer(state)
end

-- 選択中のRFCを開く
local function open_entry(state, number, resume)
    if not number then
        util.notify("No RFC under the cursor", vim.log.levels.INFO)
        return
    end

    -- 一覧から開いたときは保存した読書位置へ復元する
    local opts
    if resume then
        local position = store.position(number)
        if position then
            opts = { position = position }
        end
    end

    -- 新しいタブで開く（同じRFCが開いていれば切り替わる）
    require("rfc-browser").open(number, opts)
end

-- カーソル下のエントリ番号を返す
local function cursor_number(lines_map)
    local win = vim.api.nvim_get_current_win()
    if not vim.api.nvim_win_is_valid(win) then
        return nil
    end
    return lines_map[vim.api.nvim_win_get_cursor(win)[1]]
end

-- 最近開いたRFCからブックマークへ追加する
local function add_bookmark_from_recent(state)
    local number = cursor_number(state.recent_lines)
    if not number then
        util.notify("No RFC under the cursor", vim.log.levels.INFO)
        return
    end
    if store.is_bookmarked(number) then
        util.notify(("RFC%d is already bookmarked"):format(number), vim.log.levels.INFO)
        return
    end

    local title = ""
    for _, entry in ipairs(store.recent()) do
        if entry.number == number then
            title = entry.title or ""
            break
        end
    end
    store.add_bookmark(number, title)
    util.notify(("Added RFC%d to bookmarks"):format(number), vim.log.levels.INFO)
    render_bookmarks(state)
    update_footer(state)
end

-- ブックマーク一覧から削除する
local function remove_bookmark_from_list(state)
    local number = cursor_number(state.bookmark_lines)
    if not number then
        util.notify("No bookmark under the cursor", vim.log.levels.INFO)
        return
    end
    if store.remove_bookmark(number) then
        util.notify(("Removed RFC%d from bookmarks"):format(number), vim.log.levels.INFO)
    else
        util.notify(("RFC%d is not bookmarked"):format(number), vim.log.levels.INFO)
    end
    render_bookmarks(state)
    update_footer(state)
end

-- 一覧から本文キャッシュを追加・削除する
local function toggle_cache_from_list(state, number)
    if not number then
        util.notify("No RFC under the cursor", vim.log.levels.INFO)
        return
    end

    local function refresh()
        render_bookmarks(state)
        render_recent(state)
        update_footer(state)
    end

    if rfc.has_body_cache_for(number) then
        local choice = vim.fn.confirm(("Remove the cached body for RFC%d?"):format(number), "&Yes\n&No", 1)
        if choice ~= 1 or states[state.buf] ~= state then
            return
        end
        if rfc.clear_body_cache(number) then
            util.notify(("Removed the body cache for RFC%d"):format(number), vim.log.levels.INFO)
        end
        refresh()
        return
    end

    local choice = vim.fn.confirm(("Cache the body for RFC%d?"):format(number), "&Yes\n&No", 1)
    if choice ~= 1 or states[state.buf] ~= state then
        return
    end

    util.notify(("Caching RFC%d..."):format(number), vim.log.levels.INFO)
    rfc.load(number, {}, function(err, doc)
        if states[state.buf] ~= state then
            return
        end
        if err then
            util.notify(err, vim.log.levels.ERROR)
            return
        end
        if rfc.cache_body(doc) then
            util.notify(("Cached the body for RFC%d"):format(number), vim.log.levels.INFO)
        else
            util.notify(("Failed to cache RFC%d"):format(number), vim.log.levels.ERROR)
        end
        refresh()
    end)
end

-- Homeタブのqは、RFCBrowser全体を閉じる（タブ状態は保持）
local function close_all_tabs()
    require("rfc-browser.ui.tabs").close_all()
end

local function switch_tab(direction)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        tabs.next(direction)
    end
end

-- 一覧ウィンドウのキーマップを設定する
local function set_list_keymaps(state, buf, kind)
    local km = config.keys()
    local desc = config.descs(kind == "bookmarks" and "remove" or kind == "recent" and "add" or "list")
    local lines_map = kind == "results" and state.result_lines
        or kind == "bookmarks" and state.bookmark_lines
        or state.recent_lines

    vim.keymap.set("n", km.next_window, function()
        cycle(state, 1)
    end, { buffer = buf, nowait = true, desc = desc.next_window })

    vim.keymap.set("n", km.prev_window, function()
        cycle(state, -1)
    end, { buffer = buf, nowait = true, desc = desc.prev_window })

    vim.keymap.set("n", km.help, function()
        help_ui.toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })

    vim.keymap.set("n", km.follow, function()
        -- ブックマークと履歴からは続きの位置で開く
        open_entry(state, cursor_number(lines_map), kind == "bookmarks" or kind == "recent")
    end, { buffer = buf, nowait = true, desc = desc.follow })

    vim.keymap.set("n", km.search, function()
        focus_prompt(state)
    end, { buffer = buf, nowait = true, desc = desc.search })

    vim.keymap.set("n", km.bookmarks, function()
        focus_bookmarks(state)
    end, { buffer = buf, nowait = true, desc = desc.bookmarks })

    vim.keymap.set("n", km.recent, function()
        focus_recent(state)
    end, { buffer = buf, nowait = true, desc = desc.recent })

    vim.keymap.set("n", km.filters, function()
        open_filter_window(state)
    end, { buffer = buf, nowait = true, desc = desc.filters })

    vim.keymap.set("n", km.close_all, function()
        close_all_tabs()
    end, { buffer = buf, nowait = true, desc = desc.close_all })

    vim.keymap.set("n", km.close_all_alt, function()
        close_all_tabs()
    end, { buffer = buf, nowait = true, desc = desc.close_all })

    vim.keymap.set("n", km.tab_next, function()
        switch_tab(1)
    end, { buffer = buf, nowait = true, desc = desc.tab_next })

    vim.keymap.set("n", km.tab_prev, function()
        switch_tab(-1)
    end, { buffer = buf, nowait = true, desc = desc.tab_prev })

    if kind == "bookmarks" then
        vim.keymap.set("n", km.bookmark, function()
            remove_bookmark_from_list(state)
        end, { buffer = buf, nowait = true, desc = desc.bookmark })
    elseif kind == "recent" then
        vim.keymap.set("n", km.bookmark, function()
            add_bookmark_from_recent(state)
        end, { buffer = buf, nowait = true, desc = desc.bookmark })
    end

    -- Bookmarks / Recent からも本文キャッシュを切り替えられるようにする
    if kind == "bookmarks" or kind == "recent" then
        vim.keymap.set("n", km.cache, function()
            toggle_cache_from_list(state, cursor_number(lines_map))
        end, { buffer = buf, nowait = true, desc = desc.cache })
    end
end

-- 検索プロンプトのキーマップを設定する
local function set_prompt_keymaps(state)
    local buf = state.prompt_buf
    local km = config.keys()
    local desc = config.descs("prompt")

    -- 補完中のキー操作をそのまま Neovim へ渡す
    local function feed(keys)
        vim.api.nvim_feedkeys(
            vim.api.nvim_replace_termcodes(keys, true, false, true),
            "n",
            false
        )
    end

    vim.keymap.set("i", km.next_window, function()
        if move_completion(state, 1) then
            return
        end
        cycle(state, 1)
    end, { buffer = buf, nowait = true, desc = desc.next_window })

    vim.keymap.set("i", km.prev_window, function()
        if move_completion(state, -1) then
            return
        end
        cycle(state, -1)
    end, { buffer = buf, nowait = true, desc = desc.prev_window })

    vim.keymap.set("i", "<C-n>", function()
        move_completion(state, 1)
    end, { buffer = buf, nowait = true, desc = "RFC: Next completion" })

    vim.keymap.set("i", "<C-p>", function()
        move_completion(state, -1)
    end, { buffer = buf, nowait = true, desc = "RFC: Previous completion" })

    vim.keymap.set("i", "<Esc>", function()
        if completion_visible(state) then
            close_completion(state)
            return
        end
        feed("<Esc>")
    end, { buffer = buf, nowait = true, desc = "RFC: Cancel completion" })

    vim.keymap.set("i", km.help, function()
        vim.cmd("stopinsert")
        help_ui.toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })

    vim.keymap.set("i", km.follow, function()
        if accept_completion(state) then
            return
        end
        focus_results(state)
    end, { buffer = buf, nowait = true, desc = desc.follow })

    vim.keymap.set("n", km.next_window, function()
        cycle(state, 1)
    end, { buffer = buf, nowait = true, desc = desc.next_window })

    vim.keymap.set("n", km.prev_window, function()
        cycle(state, -1)
    end, { buffer = buf, nowait = true, desc = desc.prev_window })

    vim.keymap.set("n", km.follow, function()
        focus_results(state)
    end, { buffer = buf, nowait = true, desc = desc.follow })

    vim.keymap.set("n", km.help, function()
        help_ui.toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })

    local start_insert = function()
        vim.cmd("startinsert!")
    end
    vim.keymap.set("n", km.insert, start_insert, { buffer = buf, nowait = true, desc = desc.insert })
    vim.keymap.set("n", km.insert_alt, start_insert, { buffer = buf, nowait = true, desc = desc.insert })

    -- 入力欄でも一覧への移動を使えるようにする
    -- s はノーマルモードの置換と衝突するためマップしない
    vim.keymap.set("n", km.bookmarks, function()
        focus_bookmarks(state)
    end, { buffer = buf, nowait = true, desc = desc.bookmarks })

    vim.keymap.set("n", km.recent, function()
        focus_recent(state)
    end, { buffer = buf, nowait = true, desc = desc.recent })

    vim.keymap.set("n", km.filters, function()
        open_filter_window(state)
    end, { buffer = buf, nowait = true, desc = desc.filters })

    -- 入力欄は通常のバッファとして編集できるようにする。
    -- x はタブを閉じるキーだが Home では不要なので、入力欄でも一覧でも
    -- マップせず、ノーマルモードの1文字削除として使えるようにする。
    vim.keymap.set("n", km.close_all, function()
        close_all_tabs()
    end, { buffer = buf, nowait = true, desc = desc.close_all })

    vim.keymap.set("n", km.close_all_alt, function()
        close_all_tabs()
    end, { buffer = buf, nowait = true, desc = desc.close_all })

    vim.keymap.set("n", km.tab_next, function()
        switch_tab(1)
    end, { buffer = buf, nowait = true, desc = desc.tab_next })

    vim.keymap.set("n", km.tab_prev, function()
        switch_tab(-1)
    end, { buffer = buf, nowait = true, desc = desc.tab_prev })
end

-- トップページの状態を作る（ウィンドウはまだ開かない）
function M.create()
    local layout = compute_layout()
    local parent_win = vim.api.nvim_get_current_win()

    local prompt_buf = vim.api.nvim_create_buf(false, true)
    init_prompt_buffer(prompt_buf)

    local prompt_frame_buf = vim.api.nvim_create_buf(false, true)
    init_frame_buffer(prompt_frame_buf)

    local results_buf = vim.api.nvim_create_buf(false, true)
    init_list_buffer(results_buf)

    local bookmarks_buf = vim.api.nvim_create_buf(false, true)
    init_list_buffer(bookmarks_buf)

    local recent_buf = vim.api.nvim_create_buf(false, true)
    init_list_buffer(recent_buf)

    local state = {
        buf = prompt_buf,
        prompt_buf = prompt_buf,
        prompt_frame_buf = prompt_frame_buf,
        results_buf = results_buf,
        bookmarks_buf = bookmarks_buf,
        recent_buf = recent_buf,
        parent_win = parent_win,
        layout = layout,
        query = "",
        last_query = nil,
        index_error = nil,
        filters = {
            statuses = {},
            streams = {},
            hide_obsoleted = false,
        },
        results = {},
        result_lines = {},
        bookmark_lines = {},
        recent_lines = {},
        active = false,
    }
    states[prompt_buf] = state

    set_prompt_keymaps(state)
    set_list_keymaps(state, results_buf, "results")
    set_list_keymaps(state, bookmarks_buf, "bookmarks")
    set_list_keymaps(state, recent_buf, "recent")

    -- 入力のたびに検索結果を絞り込む
    -- 行指向の貼り付けにも対応するため、複数行は1行に戻す
    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
        buffer = prompt_buf,
        callback = function(event)
            vim.schedule(function()
                if states[prompt_buf] ~= state then
                    return
                end
                normalize_prompt(state)
                update_results(state)
                if event.event == "TextChangedI" then
                    update_completion(state)
                end
            end)
        end,
    })

    -- 補完候補の表示タイミングと後始末
    vim.api.nvim_create_autocmd("InsertEnter", {
        buffer = prompt_buf,
        callback = function()
            vim.schedule(function()
                if states[prompt_buf] == state then
                    update_completion(state)
                end
            end)
        end,
    })
    vim.api.nvim_create_autocmd("InsertLeave", {
        buffer = prompt_buf,
        callback = function()
            close_completion(state)
        end,
    })

    render_bookmarks(state)
    render_recent(state)
    update_results(state)

    -- 最初にindexを読み込んでおく
    index.ensure(function(err)
        if states[prompt_buf] ~= state then
            return
        end
        state.index_error = err
        update_results(state)
    end)

    return state
end

-- トップページをアクティブにする
function M.activate(state)
    if not state or not state.prompt_buf or not vim.api.nvim_buf_is_valid(state.prompt_buf) then
        return
    end

    state.active = true
    state.layout = compute_layout()

    -- index の更新確認が終わったら、空の検索結果に出すメタデータを描き直す
    if state.index_unsubscribe then
        state.index_unsubscribe()
    end
    state.index_unsubscribe = index.on_change(function()
        vim.schedule(function()
            if not state.active or states[state.buf] ~= state then
                return
            end
            if get_query(state) ~= "" then
                return
            end
            update_results(state)
        end)
    end)

    state.prompt_frame = open_window(state.prompt_frame_buf, state.layout.prompt, {
        border = true,
        focusable = false,
    })
    state.prompt_win = open_window(state.prompt_buf, state.layout.prompt_input, {
        border = false,
        cursorline = false,
    })
    state.results_win = open_window(state.results_buf, state.layout.results, {
        title = " Search Results ",
        cursorline = true,
    })
    state.bookmarks_win = open_window(state.bookmarks_buf, state.layout.bookmarks, {
        title = " Bookmarks ",
        cursorline = true,
    })
    state.recent_win = open_window(state.recent_buf, state.layout.recent, {
        title = " Recent RFCs ",
        cursorline = true,
    })

    -- 画面下部にキーヘルプを常時表示する
    state.footer = footer_ui.open({
        row = state.layout.footer.row,
        col = state.layout.footer.col,
        width = state.layout.footer.width,
        height = state.layout.footer.height,
        text = "",
    })
    update_filter_icon(state)

    render_bookmarks(state)
    render_recent(state)
    update_results(state)
    focus_prompt(state)
end

-- トップページを非アクティブにする（バッファは保持する）
function M.deactivate(state)
    if not state or not state.active then
        return
    end

    close_completion(state)
    pcall(vim.cmd, "stopinsert")
    footer_ui.close(state.footer)
    for _, win in ipairs({ state.prompt_frame, state.prompt_win, state.results_win, state.bookmarks_win, state.recent_win }) do
        if win and vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, true)
        end
    end

    state.prompt_frame = nil
    state.prompt_win = nil
    state.results_win = nil
    state.bookmarks_win = nil
    state.recent_win = nil
    state.footer = nil
    state.active = false

    if state.index_unsubscribe then
        state.index_unsubscribe()
        state.index_unsubscribe = nil
    end
end

-- トップページを開く（単体利用・テスト用）
function M.open()
    local state = M.create()
    M.activate(state)
    return state.buf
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
    M.deactivate(state)
    pcall(vim.cmd, "stopinsert")
    footer_ui.close(state.footer)
    for _, win in ipairs({ state.prompt_frame, state.prompt_win, state.results_win, state.bookmarks_win, state.recent_win }) do
        if win and vim.api.nvim_win_is_valid(win) then
            pcall(vim.api.nvim_win_close, win, true)
        end
    end
    for _, list_buf in ipairs({ state.prompt_buf, state.results_buf, state.bookmarks_buf, state.recent_buf }) do
        if list_buf and vim.api.nvim_buf_is_valid(list_buf) then
            pcall(vim.api.nvim_buf_delete, list_buf, { force = true })
        end
    end
    if state.parent_win and vim.api.nvim_win_is_valid(state.parent_win) then
        pcall(vim.api.nvim_set_current_win, state.parent_win)
    end
end

-- 検索結果のタイトルを組み立てる
local function results_title(state)
    if state.query and state.query ~= "" and index.is_ready() then
        return (" Search Results (%d) "):format(#state.results)
    end
    return " Search Results "
end

-- 画面サイズに合わせて各ウィンドウを再配置する
function M.refresh(buf)
    local state = states[buf]
    if not state then
        return
    end

    local layout = compute_layout()
    state.layout = layout

    local function move(win, cfg, title)
        if not win or not vim.api.nvim_win_is_valid(win) then
            return
        end
        pcall(vim.api.nvim_win_set_config, win, {
            relative = "editor",
            row = cfg.row,
            col = cfg.col,
            width = cfg.width,
            height = cfg.height,
            title = title,
            title_pos = title and "center" or nil,
        })
    end

    move(state.prompt_frame, layout.prompt, nil)
    move(state.prompt_win, layout.prompt_input, nil)
    move(state.results_win, layout.results, results_title(state))
    move(state.bookmarks_win, layout.bookmarks, " Bookmarks ")
    move(state.recent_win, layout.recent, " Recent RFCs ")

    if state.footer then
        footer_ui.resize(state.footer, {
            row = layout.footer.row,
            col = layout.footer.col,
            width = layout.footer.width,
        })
    end
    update_filter_icon(state)

    render_bookmarks(state)
    render_recent(state)
    update_results(state)
    update_footer(state)
    if completion_visible(state) then
        render_completion(state)
    end
    if state.active then
        require("rfc-browser.ui.tabs").update_bar()
    end
end

-- テスト用: 検索語を設定して結果を更新する
function M._set_query(state, query)
    if not state or not vim.api.nvim_buf_is_valid(state.prompt_buf) then
        return
    end
    vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { query })
    update_results(state)
end

-- テスト用: 補完情報を返す
function M._completion(line, col)
    return completion_for(line or "", col or #(line or ""))
end

-- テスト用: 補完候補ウィンドウを更新する
function M._update_completion(state)
    update_completion(state, true)
end

-- テスト用: 補完候補の選択を移動する
function M._move_completion(state, direction)
    return move_completion(state, direction)
end

-- テスト用: 選択中の補完候補を確定する
function M._accept_completion(state, col)
    return accept_completion(state, col)
end

-- フォーカスが移ったらフッターを更新する
vim.api.nvim_create_autocmd("WinEnter", {
    callback = function()
        local win = vim.api.nvim_get_current_win()
        for _, state in pairs(states) do
            if state.prompt_win == win or state.results_win == win
                or state.bookmarks_win == win or state.recent_win == win then
                update_footer(state)
                return
            end
        end
    end,
})

-- リサイズ時に各ウィンドウを再配置する
vim.api.nvim_create_autocmd("VimResized", {
    callback = function()
        vim.schedule(function()
            for buf in pairs(states) do
                if vim.api.nvim_buf_is_loaded(buf) then
                    M.refresh(buf)
                end
            end
        end)
    end,
})

-- バッファが消えたら状態も片付ける
vim.api.nvim_create_autocmd("BufWipeout", {
    callback = function(event)
        local state = states[event.buf]
        if state then
            M.close(event.buf)
        end
    end,
})

return M
