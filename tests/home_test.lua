-- トップページ（検索・ブックマーク・履歴）のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.o.columns = 120
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

local state_file = vim.fn.tempname() .. "/state.json"
local cache_dir = vim.fn.tempname()
config.setup({ state_file = state_file, cache_dir = cache_dir, recent_limit = 5 })

local store = require("rfc-browser.core.store")
local cache = require("rfc-browser.core.cache")
local index = require("rfc-browser.core.index")
local home = require("rfc-browser.ui.home")

-- テストデータを用意する
store.add_recent(9110, "HTTP Semantics")
store.add_recent(2119, "Key words for use in RFCs")
local long_recent_title = "Long Recent RFC " .. string.rep("y", 120)
store.add_recent(7000, long_recent_title)
store.toggle_bookmark(8446, "TLS 1.3")
store.set_position(9110, { section_index = 3, section_label = "3.1", line = 42 })
index._set({
    ["9110"] = {
        number = 9110,
        title = "HTTP Semantics",
        status = "INTERNET STANDARD",
        stream = "IETF",
        authors = { "R. Fielding" },
        area = "wit",
        wg = "httpbis",
        doi = "10.17487/RFC9110",
    },
    ["9111"] = {
        number = 9111,
        title = "HTTP/1.1",
        status = "PROPOSED STANDARD",
        stream = "IETF",
        wg = "httpwg",
    },
    ["2119"] = { number = 2119, title = "Key words for use in RFCs", status = "BEST CURRENT PRACTICE", stream = "IETF" },
    ["8446"] = { number = 8446, title = "TLS 1.3", status = "PROPOSED STANDARD", stream = "IETF" },
    ["9999"] = {
        number = 9999,
        title = "HTTP " .. string.rep("x", 200) .. " zzz",
        status = "EXPERIMENTAL",
        stream = "IETF",
    },
})
index._set_source({
    updated_at = "2026-11-28T10:00:00Z",
    checked_at = os.time({ year = 2026, month = 12, day = 5, hour = 12 }),
})

-- 行を探すヘルパ
local function find_line(lines, needle)
    for i, line in ipairs(lines) do
        if line:find(needle, 1, true) then
            return i
        end
    end
end

-- 折り返されたエントリのタイトルを連結する
local function entry_text(lines, start_line, indent)
    local parts = { lines[start_line]:sub(indent + 1) }
    local i = start_line + 1
    while i <= #lines and lines[i]:sub(1, indent) == string.rep(" ", indent) do
        parts[#parts + 1] = lines[i]:sub(indent + 1)
        i = i + 1
    end
    return table.concat(parts)
end

-- ウィンドウタイトルを文字列として取り出す
local function win_title(win)
    local chunks = vim.api.nvim_win_get_config(win).title or {}
    local out = {}
    for _, chunk in ipairs(chunks) do
        out[#out + 1] = tostring(chunk[1] or "")
    end
    return table.concat(out)
end

-- 検索窓のフィルターアイコンを取り出す
local function filter_icon(state)
    local ns = vim.api.nvim_create_namespace("rfc-browser-home-filter")
    local marks = vim.api.nvim_buf_get_extmarks(state.prompt_buf, ns, 0, -1, { details = true })
    if not marks[1] then
        return ""
    end
    local details = marks[1][4]
    if details.virt_text_pos ~= "right_align" then
        return ""
    end
    return details.virt_text[1][1]
end

-- 検索窓のフィルターアイコンのハイライトを取り出す
local function filter_icon_hl(state)
    local ns = vim.api.nvim_create_namespace("rfc-browser-home-filter")
    local marks = vim.api.nvim_buf_get_extmarks(state.prompt_buf, ns, 0, -1, { details = true })
    if not marks[1] then
        return ""
    end
    return marks[1][4].virt_text[1][2]
end

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

local function buf_lines(buf)
    return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

-- トップページの表示
local buf = home.open()
local state = home.states[buf]
t.ok(state, "home state")
t.eq(vim.api.nvim_win_get_config(state.prompt_win).relative, "editor", "prompt is floating")
t.eq(vim.api.nvim_win_get_config(state.prompt_win).zindex, 20, "prompt is in the content layer")
t.eq(vim.api.nvim_win_get_config(state.prompt_win).height, 1, "prompt is one line")
t.eq(filter_icon(state), "󰈲", "filter icon is visible at startup")
t.eq(filter_icon_hl(state), "RfcBrowserFilterIconInactive", "filter icon starts inactive")

-- 行指向の貼り付けで複数行になっても1行に戻る
vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { "http", "semantics" })
vim.api.nvim_exec_autocmds("TextChanged", { buffer = state.prompt_buf })
vim.wait(200)
t.eq(vim.api.nvim_buf_line_count(state.prompt_buf), 1, "prompt stays one line after a linewise paste")
t.ok(buf_lines(state.prompt_buf)[1]:find("http semantics", 1, true), "pasted lines are joined")
t.ok(find_line(buf_lines(state.results_buf), "RFC 9110"), "joined text searches")
t.ok(state.prompt_frame and vim.api.nvim_win_is_valid(state.prompt_frame), "prompt frame window")
t.ok(buf_lines(state.prompt_frame_buf)[1]:find("\u{f002}", 1, true), "prompt icon is shown")

-- 空になったプロンプトはプロンプト文字列に戻す
vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, {})
vim.api.nvim_exec_autocmds("TextChanged", { buffer = state.prompt_buf })
vim.wait(200)
t.eq(vim.api.nvim_buf_line_count(state.prompt_buf), 1, "empty prompt is restored")
t.eq(vim.bo[state.prompt_buf].buftype, "nofile", "prompt buffer")
t.eq(vim.bo[state.prompt_buf].filetype, "rfc-home", "prompt filetype")
t.ok(state.results_win and vim.api.nvim_win_is_valid(state.results_win), "results window")
t.ok(state.bookmarks_win and vim.api.nvim_win_is_valid(state.bookmarks_win), "bookmarks window")
t.ok(state.recent_win and vim.api.nvim_win_is_valid(state.recent_win), "recent window")
t.ok(win_title(state.bookmarks_win):find("Bookmarks", 1, true), "bookmarks title")
t.ok(win_title(state.recent_win):find("Recent RFCs", 1, true), "recent title")
t.ok(state.footer, "home footer exists")
local footer_cfg = vim.api.nvim_win_get_config(state.footer.win)
t.eq(footer_cfg.focusable, false, "footer is not focusable")
t.eq(footer_cfg.zindex, 30, "footer is in the chrome layer")
t.ok(buf_lines(state.footer.buf)[1]:find("help", 1, true), "prompt footer help")
t.eq(vim.api.nvim_buf_line_count(state.footer.buf), 2, "home footer has two lines")
t.ok(buf_lines(state.footer.buf)[1]:find("switch window", 1, true), "common footer line")
t.ok(table.concat(buf_lines(state.footer.buf), "\n"):find("results", 1, true), "prompt footer line")
t.eq(vim.api.nvim_get_current_win(), state.prompt_win, "initial focus is prompt")
t.eq(vim.api.nvim_get_mode().mode, "n", "initial prompt mode is normal")

-- メタデータ接頭辞の補完
local wg_completion = home._completion("http wg:h", #"http wg:h")
t.ok(wg_completion, "wg completion exists")
t.eq(wg_completion.field, "wg", "wg completion field")
t.eq(wg_completion.start_col, 9, "wg completion start column")
t.eq(wg_completion.items[1], "httpbis", "wg completion item")
t.ok(home._completion("wg:", #"wg:"), "empty wg completion")
local author_completion = home._completion("author:field", #"author:field")
t.eq(author_completion.items[1], '"R. Fielding"', "spaced author is quoted")
local quoted_completion = home._completion('author:"R. F', #'author:"R. F')
t.eq(quoted_completion.start_col, 9, "quoted author start column")
t.eq(quoted_completion.items[1], 'R. Fielding"', "quoted author closes the quote")
t.eq(home._completion("doi:", #"doi:"), nil, "doi needs a prefix")
t.eq(home._completion("doi:10.", #"doi:10.").items[1], "10.17487/RFC9110", "doi completion")
t.eq(home._completion("http", #"http"), nil, "plain text has no completion")
t.eq(home._completion("unknown:value", #"unknown:value"), nil, "unknown prefix has no completion")

-- 補完候補ウィンドウの表示・移動・確定
vim.api.nvim_set_current_win(state.prompt_win)
vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { "wg:h" })
vim.api.nvim_win_set_cursor(state.prompt_win, { 1, 4 })
home._update_completion(state)
t.ok(state.completion, "completion popup opens")
local popup_cfg = vim.api.nvim_win_get_config(state.completion.win)
t.eq(popup_cfg.border[1], "╭", "completion popup has a border")
t.eq(buf_lines(state.completion.buf)[1], "httpbis", "completion first item")
home._move_completion(state, 1)
t.eq(state.completion.index, 2, "completion selection moves")
home._accept_completion(state, 4)
t.eq(buf_lines(state.prompt_buf)[1], "wg:httpwg", "completion is accepted")
t.eq(state.completion, nil, "completion popup closes after accepting")
state.suppress_completion = false
home._set_query(state, "")

-- index のメタデータが空の検索結果に表示されること
local empty_lines = buf_lines(state.results_buf)
t.ok(find_line(empty_lines, "Index updated 2026-11-28"), "index updated date")
t.ok(find_line(empty_lines, "Last checked 2026-12-05"), "index checked date")
t.ok(find_line(empty_lines, "author: area: wg: doi:"), "metadata search help")

-- index の更新通知でメタデータが描き直されること
index._set_source({
    updated_at = "2026-12-01T10:00:00Z",
    checked_at = os.time({ year = 2026, month = 12, day = 5, hour = 12 }),
})
index._notify_change()
vim.wait(100)
t.ok(find_line(buf_lines(state.results_buf), "Index updated 2026-12-01"), "metadata refreshes on index update")

-- 入力欄はノーマルモードでも自由に編集できること
vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { "foo bar" })
vim.api.nvim_win_set_cursor(state.prompt_win, { 1, 6 })
press("0x")
t.eq(buf_lines(state.prompt_buf)[1], "oo bar", "normal-mode x edits the prompt")
t.ok(vim.bo[state.prompt_buf].modifiable, "prompt stays modifiable")

-- s が置換操作として使えること
vim.api.nvim_buf_set_lines(state.prompt_buf, 0, -1, false, { "http" })
vim.api.nvim_win_set_cursor(state.prompt_win, { 1, 0 })
press("sX<Esc>")
t.eq(buf_lines(state.prompt_buf)[1], "Xttp", "normal-mode s substitutes a character")

-- x と s は入力欄でマップされていないこと
t.eq(vim.fn.maparg("x", "n", false, true).buffer, nil, "x is not mapped in the prompt")
t.eq(vim.fn.maparg("s", "n", false, true).buffer, nil, "s is not mapped in the prompt")

-- b / r / f は入力欄からも移動できること
t.eq(vim.fn.maparg("b", "n", false, true).buffer, 1, "b is mapped in the prompt")
t.eq(vim.fn.maparg("r", "n", false, true).buffer, 1, "r is mapped in the prompt")
t.eq(vim.fn.maparg("f", "n", false, true).buffer, 1, "f is mapped in the prompt")
vim.api.nvim_set_current_win(state.prompt_win)
press("b")
t.eq(vim.api.nvim_get_current_win(), state.bookmarks_win, "b moves to bookmarks from the prompt")

-- Home の一覧では x をマップしないこと
t.eq(vim.fn.maparg("x", "n", false, true).buffer, nil, "x is not mapped in the bookmarks list")
vim.api.nvim_set_current_win(state.prompt_win)

-- 各ウィンドウの枠線が重ならず、画面内に収まること
local function border_box(cfg)
    return {
        top = cfg.row,
        bottom = cfg.row + cfg.height + 1,
        left = cfg.col,
        right = cfg.col + cfg.width + 1,
    }
end

local prompt_box = border_box(state.layout.prompt)
local results_box = border_box(state.layout.results)
local bookmarks_box = border_box(state.layout.bookmarks)
local recent_box = border_box(state.layout.recent)
t.ok(prompt_box.bottom < results_box.top, "prompt and results borders do not overlap")
t.ok(bookmarks_box.bottom < recent_box.top, "bookmarks and recent borders do not overlap")
t.ok(prompt_box.right < bookmarks_box.left, "left and right columns do not overlap")
t.ok(results_box.bottom < state.layout.footer.row, "results border fits above footer")
t.ok(recent_box.bottom < state.layout.footer.row, "recent border fits above footer")
t.ok(prompt_box.top >= 0, "prompt border is inside screen")

-- フッターは画面全体ではなくRFCBrowserのウィンドウ幅に合わせる
t.eq(footer_cfg.col, prompt_box.left, "footer aligns with RFCBrowser left edge")
t.eq(footer_cfg.width, bookmarks_box.right - prompt_box.left + 1, "footer aligns with RFCBrowser width")
t.eq(footer_cfg.row, results_box.bottom + 1, "footer touches results border")
t.eq(footer_cfg.row, recent_box.bottom + 1, "footer touches recent border")
t.ok(footer_cfg.row + 1 < vim.o.lines - vim.o.cmdheight, "footer is inside the frame")

-- 右側の一覧にブックマークと履歴が表示されること
local bm_lines = buf_lines(state.bookmarks_buf)
local bm_line = find_line(bm_lines, "RFC 8446")
t.ok(bm_line, "bookmark entry")
t.eq(state.bookmark_lines[bm_line], 8446, "bookmark number")
local recent_lines = buf_lines(state.recent_buf)
local recent_line = find_line(recent_lines, "RFC 9110")
t.ok(recent_line, "recent entry")
t.eq(state.recent_lines[recent_line], 9110, "recent number")

-- 長いタイトルも折り返して、継続行をインデントすること
local long_recent_line = find_line(recent_lines, "RFC 7000")
t.ok(long_recent_line, "long recent entry")
t.eq(entry_text(recent_lines, long_recent_line, 12), long_recent_title,
    "recent title wraps with a hanging indent")
t.ok(recent_lines[long_recent_line + 1]
    and recent_lines[long_recent_line + 1]:sub(1, 12) == string.rep(" ", 12),
    "recent continuation is indented")

-- Recent から開くと保存位置を渡すこと
local open_module = require("rfc-browser")
local original_open = open_module.open
local opened = nil
open_module.open = function(number, opts)
    opened = { number = number, opts = opts }
end
vim.api.nvim_set_current_win(state.recent_win)
vim.api.nvim_win_set_cursor(state.recent_win, { recent_line, 0 })
press("<CR>")
open_module.open = original_open
t.eq(opened.number, 9110, "recent opens the selected RFC")
t.eq(opened.opts.position.section_index, 3, "recent passes the saved position")
vim.api.nvim_set_current_win(state.prompt_win)

-- 検索語を入れると結果が絞り込まれること
home._set_query(state, "http")
t.eq(state.query, "http", "query")
t.ok(win_title(state.results_win):find("Search Results", 1, true), "results title")
local result_lines = buf_lines(state.results_buf)
t.ok(find_line(result_lines, "HTTP Semantics"), "result entry")
local result_line = find_line(result_lines, "RFC 9110  HTTP Semantics")
t.ok(result_line, "result line")
t.eq(state.result_lines[result_line], 9110, "result number")
t.eq(find_line(result_lines, "Index updated"), nil, "metadata hidden while searching")
t.eq(find_line(result_lines, "author: area: wg: doi:"), nil, "search help hidden while searching")

-- マッチしたタイトル部分が強調されること
local function find_hl_marks(buf, hl)
    local out = {}
    for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, { details = true })) do
        if mark[4].hl_group == hl then
            out[#out + 1] = mark
        end
    end
    return out
end

local function has_hl_mark(buf, hl, row, col, end_col)
    for _, mark in ipairs(find_hl_marks(buf, hl)) do
        if mark[2] == row and mark[3] == col and mark[4].end_col == end_col then
            return true
        end
    end
    return false
end

t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", result_line - 1, 12, 16),
    "http is highlighted in the title")

-- 複数トークンはそれぞれのマッチ位置が強調されること
home._set_query(state, "http sem")
local sem_line = find_line(buf_lines(state.results_buf), "RFC 9110")
t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", sem_line - 1, 12, 16),
    "http token is highlighted")
t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", sem_line - 1, 17, 20),
    "sem token is highlighted")

-- 番号検索ではRFC番号の一致部分が強調されること
home._set_query(state, "911")
local number_line = find_line(buf_lines(state.results_buf), "RFC 9110")
t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", number_line - 1, 6, 9),
    "number prefix is highlighted")

-- 長いタイトルは折り返し、継続行をタイトル開始位置に揃えること
home._set_query(state, "http zzz")
local long_line = find_line(buf_lines(state.results_buf), "RFC 9999")
t.ok(long_line, "long title result")
local long_lines = buf_lines(state.results_buf)
local long_title = "HTTP " .. string.rep("x", 200) .. " zzz"
t.eq(entry_text(long_lines, long_line, 12), long_title, "long result wraps with a hanging indent")
t.ok(long_lines[long_line + 1]
    and long_lines[long_line + 1]:sub(1, 12) == string.rep(" ", 12),
    "result continuation is indented")
t.eq(state.result_lines[long_line], 9999, "first wrapped line selects the RFC")
t.eq(state.result_lines[long_line + 1], 9999, "continuation line selects the RFC")
t.eq(find_line(long_lines, "…"), nil, "long result is not truncated")
t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", long_line - 1, 12, 16),
    "match is highlighted in a wrapped title")

-- メタデータ接頭辞でも検索でき、タイトル語の強調は残ること
home._set_query(state, "author:fielding")
t.ok(find_line(buf_lines(state.results_buf), "RFC 9110"), "author prefix finds RFC")
home._set_query(state, "author:fielding http")
local author_http_line = find_line(buf_lines(state.results_buf), "RFC 9110")
t.ok(author_http_line, "author and title query finds RFC")
t.ok(has_hl_mark(state.results_buf, "RfcBrowserHomeMatch", author_http_line - 1, 12, 16),
    "title term is still highlighted")
home._set_query(state, "http")

-- f でフィルターを選択できること
local filter_ui = require("rfc-browser.ui.filter")
local original_filter_open = filter_ui.open
filter_ui.open = function(_, statuses, streams, cb)
    t.ok(find_line(statuses, "INTERNET STANDARD"), "status choices include standard")
    t.ok(find_line(streams, "IETF"), "stream choices include IETF")
    cb({ statuses = { "INTERNET STANDARD" }, streams = {}, hide_obsoleted = false })
end
vim.api.nvim_set_current_win(state.results_win)
press("f")
filter_ui.open = original_filter_open
t.eq(#state.filters.statuses, 1, "status filter selected")
t.eq(state.filters.statuses[1], "INTERNET STANDARD", "status filter value")
t.eq(filter_icon(state), "󰈲", "filter icon stays the same")
t.eq(filter_icon_hl(state), "RfcBrowserFilterIconActive", "filter icon uses the active color")
local filtered_lines = buf_lines(state.results_buf)
t.ok(find_line(filtered_lines, "RFC 9110"), "filtered standard result")
t.eq(find_line(filtered_lines, "RFC 9111"), nil, "non-matching status removed")

-- フィルターを解除できること
filter_ui.open = function(_, _, _, cb)
    cb({ statuses = {}, streams = {}, hide_obsoleted = false })
end
press("f")
filter_ui.open = original_filter_open
t.eq(#state.filters.statuses, 0, "status filter cleared")
t.eq(filter_icon(state), "󰈲", "filter icon stays the same when cleared")
t.eq(filter_icon_hl(state), "RfcBrowserFilterIconInactive", "filter icon uses the inactive color")
t.ok(find_line(buf_lines(state.results_buf), "RFC 9111"), "unfiltered result restored")

-- C-n で検索結果へ移動すること
vim.api.nvim_set_current_win(state.prompt_win)
press("<Tab>")
t.eq(vim.api.nvim_get_current_win(), state.results_win, "Tab moves to results")
t.ok(table.concat(buf_lines(state.footer.buf), "\n"):find("open", 1, true), "results footer help")

-- Enter で検索プロンプトから結果へ移動すること
vim.api.nvim_set_current_win(state.prompt_win)
press("<CR>")
t.eq(vim.api.nvim_get_current_win(), state.results_win, "enter moves to results")

-- b / r / s で各ゾーンへ移動すること
press("b")
t.eq(vim.api.nvim_get_current_win(), state.bookmarks_win, "b moves to bookmarks")
t.ok(table.concat(buf_lines(state.footer.buf), "\n"):find("remove bookmark", 1, true), "bookmarks footer has m")
press("r")
t.eq(vim.api.nvim_get_current_win(), state.recent_win, "r moves to recent")
t.ok(table.concat(buf_lines(state.footer.buf), "\n"):find("add bookmark", 1, true), "recent footer has m")
press("s")
t.eq(vim.api.nvim_get_current_win(), state.prompt_win, "s moves to prompt")

-- Esc ではブラウザを閉じないこと
press("<Esc>")
t.ok(home.states[buf] == state, "esc does not close home")

-- 最近開いたRFCで m を押すとブックマークへ追加されること
vim.api.nvim_set_current_win(state.recent_win)
vim.api.nvim_win_set_cursor(state.recent_win, { recent_line, 0 })
press("m")
t.eq(store.is_bookmarked(9110), true, "recent m adds bookmark")
t.ok(find_line(buf_lines(state.bookmarks_buf), "RFC 9110"), "bookmark list updated")

-- キャッシュ済みのRFCには左端にアイコンが付く
cache.write("xml/rfc9110.xml", "body")
home.refresh(state.buf)
t.ok(buf_lines(state.bookmarks_buf)[1]:find("󰆓", 1, true), "cached bookmark has an icon")
cache.remove("xml/rfc9110.xml")
home.refresh(state.buf)
t.ok(not buf_lines(state.bookmarks_buf)[1]:find("󰆓", 1, true), "uncached bookmark has no icon")

-- ブックマークで m を押すと削除されること
local updated_bm_line = find_line(buf_lines(state.bookmarks_buf), "RFC 9110")
t.ok(updated_bm_line, "added bookmark visible")
vim.api.nvim_set_current_win(state.bookmarks_win)
vim.api.nvim_win_set_cursor(state.bookmarks_win, { updated_bm_line, 0 })
press("m")
t.eq(store.is_bookmarked(9110), false, "bookmark m removes")
t.eq(find_line(buf_lines(state.bookmarks_buf), "RFC 9110"), nil, "bookmark list updated after remove")

-- Bookmarks / Recent から C でキャッシュを切り替えられること
local rfc_module = require("rfc-browser.core.rfc")
local original_rfc_load = rfc_module.load
local original_confirm = vim.fn.confirm
rfc_module.load = function(number, _, cb)
    cb(nil, {
        number = number,
        cache_key = ("xml/rfc%d.xml"):format(number),
        raw = "<rfc/>",
    })
end
vim.fn.confirm = function()
    return 1
end

for _, case in ipairs({
    { win = state.recent_win, buf = state.recent_buf, number = 9110 },
    { win = state.bookmarks_win, buf = state.bookmarks_buf, number = 8446 },
}) do
    local line = find_line(buf_lines(case.buf), ("RFC %d"):format(case.number))
    t.ok(line, ("RFC%d list entry"):format(case.number))
    vim.api.nvim_set_current_win(case.win)
    vim.api.nvim_win_set_cursor(case.win, { line, 0 })

    press("C")
    t.ok(cache.exists(("xml/rfc%d.xml"):format(case.number)),
        ("RFC%d cached from list"):format(case.number))
    t.ok(buf_lines(case.buf)[line]:find("󰆓", 1, true),
        ("RFC%d cache icon shown"):format(case.number))

    press("C")
    t.eq(cache.exists(("xml/rfc%d.xml"):format(case.number)), false,
        ("RFC%d cache removed from list"):format(case.number))
    t.ok(not buf_lines(case.buf)[line]:find("󰆓", 1, true),
        ("RFC%d cache icon removed"):format(case.number))
end

rfc_module.load = original_rfc_load
vim.fn.confirm = original_confirm
vim.api.nvim_set_current_win(state.prompt_win)

-- 結果からRFCを開く（実際の読み込みは差し替える）
local app = require("rfc-browser")
local original_open = app.open
local captured = nil
app.open = function(number, opts)
    captured = { number = number, opts = opts }
end

home._set_query(state, "http")
vim.api.nvim_set_current_win(state.results_win)
vim.api.nvim_win_set_cursor(state.results_win, { result_line, 0 })
press("<CR>")
app.open = original_open

t.ok(captured, "open called")
t.eq(captured.number, 9110, "opened number")
t.eq(home.states[buf], state, "home remains open as a tab")

-- 後片付け
home.close(buf)
t.eq(home.states[buf], nil, "home closed")
t.eq(state.prompt_win, nil, "prompt window cleared")
t.eq(state.footer, nil, "footer cleared")

-- 再度開けること
local buf2 = home.open()
local state2 = home.states[buf2]
t.ok(state2, "home reopened")
home.close(buf2)
t.eq(state2.footer, nil, "footer cleared on close")

-- index の読み込みが同期で完了しても結果が描画されること
index._reset()
local original_ensure = index.ensure
index.ensure = function(cb)
    index._set({ ["9110"] = { number = 9110, title = "HTTP Semantics" } })
    cb(nil)
end
local buf3 = home.open()
local state3 = home.states[buf3]
home._set_query(state3, "http")
t.ok(find_line(buf_lines(state3.results_buf), "HTTP Semantics"), "sync index load renders results")
index.ensure = original_ensure
home.close(buf3)

-- 後片付け
vim.fn.delete(vim.fs.dirname(state_file), "rf")

-- :RFCBrowser 単体でトップページが開くこと
vim.cmd("runtime! plugin/rfc-browser.lua")
vim.cmd("RFCBrowser")
t.eq(vim.bo.filetype, "rfc-home", "bare command opens home")
press("q")
t.ok(vim.bo.filetype ~= "rfc-home", "q closes all windows without prompt")

-- もう一度開くとHomeが復帰する
vim.cmd("RFCBrowser")
t.eq(vim.bo.filetype, "rfc-home", "reopen restores home")

print("home_test: ok")
