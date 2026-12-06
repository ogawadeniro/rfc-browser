-- RFC表示用のフローティングウィンドウ（本文＋目次）を管理するモジュール
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local rfc = require("rfc-browser.core.rfc")
local footer_ui = require("rfc-browser.ui.footer")
local highlight = require("rfc-browser.render.highlight")
local z = require("rfc-browser.ui.zindex")
local link_ui = require("rfc-browser.core.link")
local help_ui = require("rfc-browser.ui.help")

local M = {}

-- 本文のextmark用名前空間
M.namespace = vim.api.nvim_create_namespace("rfc-browser")
-- 目次の現在位置表示用名前空間
local toc_namespace = vim.api.nvim_create_namespace("rfc-browser-toc")

-- バッファごとの表示状態
local states = setmetatable({}, { __mode = "k" })
M.states = states

-- ハイライトグループを定義する
local function define_highlights()
    local groups = {
        RfcBrowserHeading1 = "@markup.heading.1",
        RfcBrowserHeading2 = "@markup.heading.2",
        RfcBrowserHeading3 = "@markup.heading.3",
        RfcBrowserMeta = "Comment",
        RfcBrowserEmph = "@markup.italic",
        RfcBrowserStrong = "@markup.bold",
        RfcBrowserCode = "@markup.raw",
        RfcBrowserUnderline = "@markup.underline",
        -- BCP 14 の要求キーワード
        RfcBrowserRequirementMust = "DiagnosticError",
        RfcBrowserRequirementShould = "DiagnosticWarn",
        RfcBrowserRequirementMay = "DiagnosticInfo",
    }
    for name, link in pairs(groups) do
        vim.api.nvim_set_hl(0, name, { link = link, default = true })
    end

    -- リンクは下線付きで表示する
    -- 内部リンクは Identifier の色をそのまま使い、外部リンクは青系にする
    local identifier = vim.api.nvim_get_hl(0, { name = "Identifier" })
    vim.api.nvim_set_hl(0, "RfcBrowserLink", {
        fg = identifier.fg,
        underline = true,
        default = true,
    })
    vim.api.nvim_set_hl(0, "RfcBrowserLinkExternal", {
        fg = 0x5FAFFF,
        underline = true,
        default = true,
    })
end

define_highlights()

-- スクラッチバッファの基本設定
local function init_scratch(buf, filetype)
    vim.bo[buf].buftype = "nofile"
    -- タブ切り替え中もバッファを保持する
    vim.bo[buf].bufhidden = "hide"
    vim.bo[buf].swapfile = false
    vim.bo[buf].undolevels = -1
    vim.bo[buf].filetype = filetype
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

-- extmarkをバッファへ適用する
local function apply_marks(buf, result)
    local ns = M.namespace
    for _, mark in ipairs(result.marks) do
        local text = result.lines[mark.line]
        if text then
            local col = math.min(mark.col, #text)
            local end_col = math.min(mark.end_col or #text, #text)
            local opts = {
                end_col = end_col,
                priority = 100,
            }
            if mark.hl then
                opts.hl_group = mark.hl
            end
            pcall(vim.api.nvim_buf_set_extmark, buf, ns, mark.line - 1, col, opts)
        end
    end
end

-- リンク情報をバッファへ適用する
local function apply_link_marks(buf, result)
    local ns = M.namespace
    for _, link in ipairs(result.links or {}) do
        local text = result.lines[link.line]
        local data = link.user_data or {}
        -- 実際に飛べるリンクだけをハイライトする
        if text and link_ui.is_followable(result, data.target) then
            local col = math.min(link.col or 0, #text)
            local end_col = math.min(link.end_col or #text, #text)
            if end_col > col then
                local hl_group = link_ui.is_external(data.target)
                    and "RfcBrowserLinkExternal"
                    or "RfcBrowserLink"
                pcall(vim.api.nvim_buf_set_extmark, buf, ns, link.line - 1, col, {
                    end_col = end_col,
                    hl_group = hl_group,
                    priority = 105,
                })
            end
        end
    end
end

-- バッファへレンダリング結果を書き込む
local function render_into(buf, doc, width)
    local result = rfc.render(doc, {
        width = width,
        show_boilerplate = config.options.show_boilerplate,
        -- 目次は専用ウィンドウに表示する
        show_toc = false,
    })

    local ns = M.namespace
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    vim.bo[buf].modifiable = true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, result.lines)
    vim.bo[buf].modifiable = false

    apply_marks(buf, result)
    apply_link_marks(buf, result)
    highlight.apply(buf, result, ns)
    return result
end

-- 画面サイズから本文・目次の配置を計算する
-- override_width: 本文の内容幅を明示したい場合（設定より優先）
local function compute_layout(override_width)
    local frame = require("rfc-browser.ui.frame").layout()
    local inner = frame.inner

    local tabbar_row = inner.top
    local top = tabbar_row + 1
    local footer_row = inner.bottom - 1
    local bottom_border = math.max(footer_row - 1, top + 2)
    local height = math.max(bottom_border - top - 1, 1)

    local show_toc = inner.width >= 76
    local toc_width = show_toc and math.min(40, math.max(22, math.floor(inner.width * 0.22))) or 0
    local body_width = inner.width - 2
    if show_toc then
        -- 目次と本文の枠が接するように間隔を空けない
        body_width = inner.width - toc_width - 4
    end

    -- 本文が狭すぎる場合は目次を諦める
    if show_toc and body_width < 30 then
        show_toc = false
        toc_width = 0
        body_width = inner.width - 2
    end

    -- 本文の最大幅を設定・引数で制限する
    local requested = override_width or config.options.text_width
    if requested and show_toc and requested + 2 > body_width then
        -- 指定幅を確保するために目次を諦める
        show_toc = false
        toc_width = 0
        body_width = inner.width - 2
    end
    if requested then
        body_width = math.min(body_width, requested + 2)
    end
    body_width = math.max(body_width, 20)

    -- 枠（左右1列ずつ）を含めた全体幅を求めて中央に寄せる
    local outer_width = body_width + 2
    if show_toc then
        outer_width = outer_width + toc_width + 2
    end
    local start_col = inner.left + math.max(math.floor((inner.width - outer_width) / 2), 0)
    local toc_col = start_col
    local body_col = start_col
    if show_toc then
        body_col = start_col + toc_width + 2
    end

    return {
        show_toc = show_toc,
        top = top,
        height = height,
        toc = {
            row = top,
            col = toc_col,
            width = toc_width,
            height = height,
        },
        body = {
            row = top,
            col = body_col,
            width = body_width,
            height = height,
        },
        -- RFCBrowserウィンドウの一番下に表示するキーヘルプ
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

-- 本文ウィンドウのタイトルを組み立てる
local function body_title(doc, width)
    local meta = doc.meta or {}
    local title = meta.title
    if not title and doc.ast and doc.ast.front then
        title = doc.ast.front.title
    end
    local base = "RFC " .. tostring(doc.number)
    if title and title ~= "" then
        base = base .. " · " .. title
    end

    -- ブックマーク・キャッシュの状態をアイコンで示す
    local store = require("rfc-browser.core.store")
    local rfc = require("rfc-browser.core.rfc")
    local icons = {}
    if store.is_bookmarked(doc.number) then
        icons[#icons + 1] = ""
    end
    if rfc.has_body_cache_for(doc.number) then
        icons[#icons + 1] = "󰆓"
    end
    local prefix = #icons > 0 and (table.concat(icons, " ") .. " ") or ""

    -- 取得元フォーマットはRFCタイトルと分けて末尾に表示する
    local suffix = "  [" .. tostring(doc.format or "?"):upper() .. "]"

    local max_base = math.max(width - 4 - util.display_width(suffix) - util.display_width(prefix), 4)
    return " " .. prefix .. util.truncate(base, max_base) .. suffix .. " "
end

-- 現在のフォーカスに合わせてフッターを更新する
local function update_footer(state)
    if not state or not state.footer then
        return
    end
    local win = vim.api.nvim_get_current_win()
    local is_toc = state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) and win == state.toc_win
    local context = is_toc and "toc" or "body"
    local first = footer_ui.items({ "help", "next_window", "tab_next", "close_all" })
    local second_names = { "history_back", "home", "tab_close", "meta" }
    if is_toc then
        second_names[#second_names + 1] = "follow"
    else
        second_names[#second_names + 1] = "bookmark"
        second_names[#second_names + 1] = "cache"
        second_names[#second_names + 1] = "follow"
        second_names[#second_names + 1] = "next_section"
    end
    local second = footer_ui.items(second_names, context)
    footer_ui.set_rows(state.footer, { first, second })
end

-- 目次の表示行を組み立てる
local function build_toc_lines(state)
    local width = math.max(state.layout.toc.width - 2, 5)
    local lines = {}
    for _, section in ipairs(state.result.sections) do
        local indent = string.rep("  ", math.max(section.depth - 1, 0))
        local number = util.format_section_number(section.number, section.depth)
        local text = indent .. (number and (number .. "  ") or "") .. section.title
        lines[#lines + 1] = util.truncate(text, width)
    end
    return lines
end

-- 目次バッファの内容を更新する
local function update_toc(state)
    if not state.toc_buf or not vim.api.nvim_buf_is_valid(state.toc_buf) then
        return
    end
    local lines = build_toc_lines(state)
    vim.bo[state.toc_buf].modifiable = true
    vim.api.nvim_buf_set_lines(state.toc_buf, 0, -1, false, lines)
    vim.bo[state.toc_buf].modifiable = false
    M.sync_toc(state.body_buf)
end

-- タブ操作（単体表示のときは従来どおり閉じる/トップへ戻る）
local function close_current_tab(state)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        return tabs.close_active()
    end
    M.close(state.body_buf)
end

local function close_browser(state)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        return tabs.close_all()
    end
    M.close(state.body_buf)
end

local function go_home_tab(state)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        return tabs.home_tab()
    end
    require("rfc-browser.ui.actions").back_home(state.body_buf)
end

local function switch_tab(direction)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        tabs.next(direction)
    end
end

-- 目次ウィンドウを開く
local function open_toc(state)
    if not state.layout.show_toc then
        return
    end

    local buf = state.toc_buf
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
        buf = vim.api.nvim_create_buf(false, true)
        init_scratch(buf, "rfc-toc")
        state.toc_buf = buf
    end

    state.toc_win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = state.layout.toc.row,
        col = state.layout.toc.col,
        width = state.layout.toc.width,
        height = state.layout.toc.height,
        style = "minimal",
        border = "rounded",
        title = " Contents ",
        title_pos = "center",
        zindex = z.CONTENT,
    })
    configure_window(state.toc_win, { cursorline = true })

    update_toc(state)

    local km = config.keys()
    local desc = config.descs("toc")

    -- 目次側のキーマップ
    vim.keymap.set("n", "<CR>", function()
        local index = vim.api.nvim_win_get_cursor(state.toc_win)[1]
        local section = state.result.sections[index]
        if section and state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
            pcall(vim.api.nvim_win_set_cursor, state.body_win, { section.line, 0 })
            M.sync_toc(state.body_buf, section.line)
            vim.api.nvim_set_current_win(state.body_win)
            update_footer(state)
        end
    end, { buffer = buf, nowait = true, desc = desc.follow })

    local focus_body = function()
        M.focus_body(state.body_buf)
    end
    vim.keymap.set("n", km.home, function()
        go_home_tab(state)
    end, { buffer = buf, nowait = true, desc = desc.home })
    vim.keymap.set("n", km.tab_next, function()
        switch_tab(1)
    end, { buffer = buf, nowait = true, desc = desc.tab_next })
    vim.keymap.set("n", km.tab_prev, function()
        switch_tab(-1)
    end, { buffer = buf, nowait = true, desc = desc.tab_prev })
    vim.keymap.set("n", km.close_all, function()
        close_browser(state)
    end, { buffer = buf, nowait = true, desc = desc.close_all })
    vim.keymap.set("n", km.close_all_alt, function()
        close_browser(state)
    end, { buffer = buf, nowait = true, desc = desc.close_all })
    vim.keymap.set("n", km.tab_close, function()
        close_current_tab(state)
    end, { buffer = buf, nowait = true, desc = desc.tab_close })
    vim.keymap.set("n", km.next_window, focus_body, { buffer = buf, nowait = true, desc = desc.next_window })
    vim.keymap.set("n", km.prev_window, focus_body, { buffer = buf, nowait = true, desc = desc.prev_window })
    vim.keymap.set("n", km.help, function()
        help_ui.toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })
    vim.keymap.set("n", km.meta, function()
        require("rfc-browser.ui.meta").open(state)
    end, { buffer = buf, nowait = true, desc = desc.meta })
    vim.keymap.set("n", km.history_back, function()
        require("rfc-browser.ui.actions").back()
    end, { buffer = buf, nowait = true, desc = desc.history_back })
    vim.keymap.set("n", km.history_forward, function()
        require("rfc-browser.ui.actions").forward()
    end, { buffer = buf, nowait = true, desc = desc.history_forward })
end

-- 本文ウィンドウを開く
local function open_body(state)
    local layout = state.layout
    local win = vim.api.nvim_open_win(state.body_buf, true, {
        relative = "editor",
        row = layout.body.row,
        col = layout.body.col,
        width = layout.body.width,
        height = layout.body.height,
        style = "minimal",
        border = "rounded",
        title = body_title(state.doc, layout.body.width),
        title_pos = "left",
        zindex = z.CONTENT,
    })
    configure_window(win, { cursorline = true })
    return win
end

-- バッファローカルのキーマップを設定する
local function set_body_keymaps(state)
    local buf = state.body_buf
    local actions = require("rfc-browser.ui.actions")
    local km = config.keys()
    local desc = config.descs("body")

    vim.keymap.set("n", km.follow, function()
        actions.follow(buf)
    end, { buffer = buf, nowait = true, desc = desc.follow })

    vim.keymap.set("n", km.next_section, function()
        actions.goto_section_offset(buf, 1)
    end, { buffer = buf, nowait = true, desc = desc.next_section })

    vim.keymap.set("n", km.prev_section, function()
        actions.goto_section_offset(buf, -1)
    end, { buffer = buf, nowait = true, desc = desc.prev_section })

    vim.keymap.set("n", km.help, function()
        help_ui.toggle(buf)
    end, { buffer = buf, nowait = true, desc = desc.help })

    vim.keymap.set("n", km.next_window, function()
        M.focus_toc(buf)
    end, { buffer = buf, nowait = true, desc = desc.next_window })

    vim.keymap.set("n", km.prev_window, function()
        M.focus_toc(buf)
    end, { buffer = buf, nowait = true, desc = desc.next_window })

    vim.keymap.set("n", km.history_back, function()
        actions.back()
    end, { buffer = buf, nowait = true, desc = desc.history_back })

    vim.keymap.set("n", km.history_forward, function()
        actions.forward()
    end, { buffer = buf, nowait = true, desc = desc.history_forward })

    vim.keymap.set("n", km.bookmark, function()
        actions.toggle_bookmark(buf)
    end, { buffer = buf, nowait = true, desc = desc.bookmark })

    vim.keymap.set("n", km.cache, function()
        actions.toggle_cache(buf)
    end, { buffer = buf, nowait = true, desc = desc.cache })

    vim.keymap.set("n", km.meta, function()
        require("rfc-browser.ui.meta").open(state)
    end, { buffer = buf, nowait = true, desc = desc.meta })

    vim.keymap.set("n", km.home, function()
        go_home_tab(state)
    end, { buffer = buf, nowait = true, desc = desc.home })

    vim.keymap.set("n", km.tab_next, function()
        switch_tab(1)
    end, { buffer = buf, nowait = true, desc = desc.tab_next })

    vim.keymap.set("n", km.tab_prev, function()
        switch_tab(-1)
    end, { buffer = buf, nowait = true, desc = desc.tab_prev })

    vim.keymap.set("n", km.close_all, function()
        close_browser(state)
    end, { buffer = buf, nowait = true, desc = desc.close_all })
    vim.keymap.set("n", km.close_all_alt, function()
        close_browser(state)
    end, { buffer = buf, nowait = true, desc = desc.close_all })
    vim.keymap.set("n", km.tab_close, function()
        close_current_tab(state)
    end, { buffer = buf, nowait = true, desc = desc.tab_close })

    -- カーソル移動に合わせて目次を同期する
    local group = vim.api.nvim_create_augroup("RfcBrowserSync" .. buf, { clear = true })
    vim.api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buffer = buf,
        callback = function()
            M.sync_toc(buf)
        end,
    })
end

-- ドキュメントの表示状態を作る（ウィンドウはまだ開かない）
function M.create(doc, opts)
    opts = opts or {}

    local parent_win = vim.api.nvim_get_current_win()
    local buf = vim.api.nvim_create_buf(false, true)
    init_scratch(buf, "rfc")

    local layout = compute_layout(opts.width)
    local state = {
        doc = doc,
        body_buf = buf,
        parent_win = parent_win,
        layout = layout,
        width_override = opts.width,
        width = math.max(layout.body.width - 2, 20),
        active = false,
        cursor = { 1, 0 },
        toc_cursor = { 1, 0 },
    }
    states[buf] = state

    state.result = render_into(buf, doc, state.width)
    state.rendered_width = state.width
    set_body_keymaps(state)
    return state
end

-- 作成済みの表示をアクティブにする
function M.activate(state)
    if not state or not state.body_buf or not vim.api.nvim_buf_is_valid(state.body_buf) then
        return
    end

    state.active = true
    state.layout = compute_layout(state.width_override)
    state.width = math.max(state.layout.body.width - 2, 20)
    if state.rendered_width ~= state.width then
        state.result = render_into(state.body_buf, state.doc, state.width)
        state.rendered_width = state.width
    end

    -- 目次を先に開き、本文を後から開いてフォーカスする
    open_toc(state)
    state.body_win = open_body(state)

    -- 画面下部にキーヘルプを常時表示する
    state.footer = footer_ui.open({
        row = state.layout.footer.row,
        col = state.layout.footer.col,
        width = state.layout.footer.width,
        height = state.layout.footer.height,
        text = "",
    })

    M.sync_toc(state.body_buf, state.cursor[1])
    pcall(vim.api.nvim_win_set_cursor, state.body_win, state.cursor)
    update_footer(state)
end

-- 表示を非アクティブにする（バッファは保持する）
function M.deactivate(state)
    if not state or not state.active then
        return
    end

    -- メタデータパネルはタブ切り替え時に閉じる
    require("rfc-browser.ui.meta").close(false)

    if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        state.cursor = vim.api.nvim_win_get_cursor(state.body_win)
        -- 読書位置を保存する
        local position = M.position(state.body_buf, state.cursor[1])
        if position then
            require("rfc-browser.core.store").set_position(state.doc.number, position)
        end
        pcall(vim.api.nvim_win_close, state.body_win, true)
    end
    if state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) then
        state.toc_cursor = vim.api.nvim_win_get_cursor(state.toc_win)
        pcall(vim.api.nvim_win_close, state.toc_win, true)
    end
    footer_ui.close(state.footer)

    state.body_win = nil
    state.toc_win = nil
    state.footer = nil
    state.active = false
end

-- ドキュメントをフローティングUIで表示する
function M.show(doc, opts)
    local state = M.create(doc, opts)
    M.activate(state)
    return state.body_buf
end

-- 目次ウィンドウへフォーカスを移す
function M.focus_toc(buf)
    local state = states[buf]
    if not state then
        return
    end
    if state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) then
        vim.api.nvim_set_current_win(state.toc_win)
        update_footer(state)
    else
        util.notify("No table of contents window (the screen may be too narrow)", vim.log.levels.INFO)
    end
end

-- 本文ウィンドウへフォーカスを移す
function M.focus_body(buf)
    local state = states[buf]
    if state and state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        vim.api.nvim_set_current_win(state.body_win)
        update_footer(state)
    end
end

-- 本文タイトルとフッターを更新する
function M.refresh_title(buf)
    local state = states[buf]
    if not state then
        return
    end
    if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        pcall(vim.api.nvim_win_set_config, state.body_win, {
            title = body_title(state.doc, state.layout.body.width),
            title_pos = "left",
        })
    end
    update_footer(state)
end

-- 本文のカーソル位置に合わせて目次を同期する
function M.sync_toc(buf, line)
    local state = states[buf]
    if not state or not state.toc_buf or not vim.api.nvim_buf_is_valid(state.toc_buf) then
        return
    end
    if not state.toc_win or not vim.api.nvim_win_is_valid(state.toc_win) then
        return
    end

    if not line then
        if not state.body_win or not vim.api.nvim_win_is_valid(state.body_win) then
            return
        end
        line = vim.api.nvim_win_get_cursor(state.body_win)[1]
    end

    -- 現在行以前で最後のセクションを探す
    local index = 1
    for i, section in ipairs(state.result.sections) do
        if section.line <= line then
            index = i
        else
            break
        end
    end

    vim.api.nvim_buf_clear_namespace(state.toc_buf, toc_namespace, 0, -1)
    pcall(vim.api.nvim_buf_set_extmark, state.toc_buf, toc_namespace, index - 1, 0, {
        line_hl_group = "Visual",
        priority = 50,
    })

    -- 目次を操作中でなければカーソルも追従させる
    if vim.api.nvim_get_current_win() ~= state.toc_win then
        pcall(vim.api.nvim_win_set_cursor, state.toc_win, { index, 0 })
    end
end

-- 現在の読書位置を返す
function M.position(buf, line)
    local state = states[buf]
    if not state then
        return nil
    end
    if not line then
        if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
            line = vim.api.nvim_win_get_cursor(state.body_win)[1]
        else
            line = state.cursor[1]
        end
    end
    line = math.max(tonumber(line) or 1, 1)

    local sections = (state.result and state.result.sections) or {}
    local index = 1
    for i, section in ipairs(sections) do
        if section.line <= line then
            index = i
        else
            break
        end
    end
    local section = sections[index]
    local label = section and util.format_section_number(section.number, section.depth) or nil
    if not label or label == "" then
        label = section and section.title or ""
    end

    return {
        section_index = index,
        section_label = label,
        line = line,
    }
end

-- 保存した読書位置へ移動する
function M.restore_position(state, position)
    if not state or not position then
        return false
    end
    if not state.body_win or not vim.api.nvim_win_is_valid(state.body_win) then
        return false
    end

    local line = tonumber(position.line) or 1
    local sections = (state.result and state.result.sections) or {}
    local section = sections[tonumber(position.section_index) or 1]
    if section and section.line then
        line = section.line
    end

    local count = vim.api.nvim_buf_line_count(state.body_buf)
    line = math.min(math.max(line, 1), math.max(count, 1))
    pcall(vim.api.nvim_win_set_cursor, state.body_win, { line, 0 })
    state.cursor = { line, 0 }
    M.sync_toc(state.body_buf, line)
    return true
end

-- 表示を閉じる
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
    footer_ui.close(state.footer)
    if state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) then
        pcall(vim.api.nvim_win_close, state.toc_win, true)
    end
    if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        pcall(vim.api.nvim_win_close, state.body_win, true)
    end
    if vim.api.nvim_buf_is_valid(buf) then
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
    if state.toc_buf and vim.api.nvim_buf_is_valid(state.toc_buf) then
        pcall(vim.api.nvim_buf_delete, state.toc_buf, { force = true })
    end
    if state.parent_win and vim.api.nvim_win_is_valid(state.parent_win) then
        pcall(vim.api.nvim_set_current_win, state.parent_win)
    end
end

-- 現在のウィンドウサイズに合わせて再レイアウトする
function M.refresh(buf)
    local state = states[buf]
    if not state then
        return
    end

    local layout = compute_layout(state.width_override)
    state.layout = layout
    state.width = math.max(layout.body.width - 2, 20)

    if state.active then
        if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
            vim.api.nvim_win_set_config(state.body_win, {
                relative = "editor",
                row = layout.body.row,
                col = layout.body.col,
                width = layout.body.width,
                height = layout.body.height,
                title = body_title(state.doc, layout.body.width),
                title_pos = "left",
            })
        end

        -- フッターも画面下部に追従させる
        if state.footer then
            footer_ui.resize(state.footer, {
                row = layout.footer.row,
                col = layout.footer.col,
                width = layout.footer.width,
            })
        end

        if layout.show_toc then
            if not state.toc_win or not vim.api.nvim_win_is_valid(state.toc_win) then
                open_toc(state)
            else
                vim.api.nvim_win_set_config(state.toc_win, {
                    relative = "editor",
                    row = layout.toc.row,
                    col = layout.toc.col,
                    width = layout.toc.width,
                    height = layout.toc.height,
                })
            end
        elseif state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) then
            pcall(vim.api.nvim_win_close, state.toc_win, true)
            state.toc_win = nil
        end
    end

    local cursor = { 1, 0 }
    if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        cursor = vim.api.nvim_win_get_cursor(state.body_win)
    end

    state.result = render_into(buf, state.doc, state.width)
    state.rendered_width = state.width
    update_toc(state)

    if state.body_win and vim.api.nvim_win_is_valid(state.body_win) then
        pcall(vim.api.nvim_win_set_cursor, state.body_win, {
            math.min(cursor[1], #state.result.lines),
            cursor[2],
        })
    end
    if state.active then
        update_footer(state)
        require("rfc-browser.ui.tabs").update_bar()
    end
end

-- フォーカスが本文・目次へ移ったらフッターの文言を更新する
vim.api.nvim_create_autocmd("WinEnter", {
    callback = function()
        local current_buf = vim.api.nvim_get_current_buf()
        for _, state in pairs(states) do
            if state.body_buf == current_buf or state.toc_buf == current_buf then
                update_footer(state)
                return
            end
        end
    end,
})

-- リサイズ時に自動で再レイアウトする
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

-- バッファが消えたら目次も片付ける
vim.api.nvim_create_autocmd("BufWipeout", {
    callback = function(event)
        local state = states[event.buf]
        if state then
            states[event.buf] = nil
            footer_ui.close(state.footer)
            if state.toc_win and vim.api.nvim_win_is_valid(state.toc_win) then
                pcall(vim.api.nvim_win_close, state.toc_win, true)
            end
        end
    end,
})

-- 終了時にアクティブなRFCの読書位置を保存する
vim.api.nvim_create_autocmd("VimLeavePre", {
    callback = function()
        local store = require("rfc-browser.core.store")
        for buf, state in pairs(states) do
            if state.active and state.doc and state.body_win
                and vim.api.nvim_win_is_valid(state.body_win) then
                local line = vim.api.nvim_win_get_cursor(state.body_win)[1]
                local position = M.position(buf, line)
                if position then
                    store.set_position(state.doc.number, position)
                end
            end
        end
    end,
})

return M
