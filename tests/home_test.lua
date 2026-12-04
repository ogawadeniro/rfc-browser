-- トップページ（検索・ブックマーク・履歴）のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

local state_file = vim.fn.tempname() .. "/state.json"
config.setup({ state_file = state_file, recent_limit = 5 })

local store = require("rfc-browser.core.store")
local index = require("rfc-browser.core.index")
local home = require("rfc-browser.ui.home")

-- テストデータを用意する
store.add_recent(9110, "HTTP Semantics")
store.add_recent(2119, "Key words for use in RFCs")
store.toggle_bookmark(8446, "TLS 1.3")
index._set({
    ["9110"] = { number = 9110, title = "HTTP Semantics" },
    ["9111"] = { number = 9111, title = "HTTP/1.1" },
    ["2119"] = { number = 2119, title = "Key words for use in RFCs" },
    ["8446"] = { number = 8446, title = "TLS 1.3" },
})

-- 行を探すヘルパ
local function find_line(lines, needle)
    for i, line in ipairs(lines) do
        if line:find(needle, 1, true) then
            return i
        end
    end
end

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

-- トップページの表示
local buf = home.open()
local state = home.states[buf]
t.ok(state, "home state")
t.eq(vim.api.nvim_win_get_config(state.win).relative, "editor", "home is floating")

t.ok(find_line(state.lines, "RFC Browser"), "title")
t.ok(find_line(state.lines, "検索:"), "search prompt")
t.ok(find_line(state.lines, "ブックマーク"), "bookmarks section")
t.ok(find_line(state.lines, "最近開いた RFC"), "recent section")

-- ブックマークと履歴のエントリ
local bm_line = find_line(state.lines, "RFC 8446")
t.ok(bm_line, "bookmark entry")
t.eq(state.entry_lines[bm_line], 8446, "bookmark number")
local recent_line = find_line(state.lines, "RFC 9110")
t.ok(recent_line, "recent entry")
t.eq(state.entry_lines[recent_line], 9110, "recent number")

-- 検索
local original_input = vim.ui.input
local input_called = false

-- 検索行で <CR> すると検索プロンプトが開く
vim.ui.input = function(_, cb)
    input_called = true
    cb("http")
end
vim.api.nvim_set_current_win(state.win)
vim.api.nvim_win_set_cursor(state.win, { state.search_line, 0 })
press("<CR>")
vim.ui.input = original_input
t.ok(input_called, "search from search line")
t.eq(state.mode, "results", "search line results mode")
press("q")
t.eq(state.mode, "home", "back from search line")

-- "/" でも検索できる
input_called = false
vim.ui.input = function(_, cb)
    input_called = true
    cb("http")
end

vim.api.nvim_set_current_win(state.win)
press("/")
vim.ui.input = original_input

t.ok(input_called, "search input called")
t.eq(state.mode, "results", "results mode")
t.ok(find_line(state.lines, "検索結果: http"), "results header")
t.ok(find_line(state.lines, "HTTP Semantics"), "result entry")
local result_line = find_line(state.lines, "RFC 9110  HTTP Semantics")
t.ok(result_line, "result line")
t.eq(state.entry_lines[result_line], 9110, "result number")

-- 結果からRFCを開く（実際の読み込みは差し替える）
local app = require("rfc-browser")
local original_open = app.open
local captured = nil
app.open = function(number, opts)
    captured = { number = number, opts = opts }
end

press("<CR>")
app.open = original_open

t.ok(captured, "open called")
t.eq(captured.number, 9110, "opened number")
t.ok(captured.opts and captured.opts.on_before_open, "callback provided")

-- 読み込み成功後にトップページが閉じること
captured.opts.on_before_open()
t.eq(home.states[buf], nil, "home closed after open")
t.ok(not vim.api.nvim_win_is_valid(state.win), "home window closed")

-- 検索結果から q でトップへ戻れること
local buf2 = home.open()
local state2 = home.states[buf2]
vim.ui.input = function(_, cb)
    cb("http")
end
vim.api.nvim_set_current_win(state2.win)
press("/")
vim.ui.input = original_input
t.eq(state2.mode, "results", "second search results")
press("q")
t.eq(state2.mode, "home", "back to home")
t.ok(find_line(state2.lines, "ブックマーク"), "home rendered again")
home.close(buf2)

-- 本文から gh でトップページへ戻れること
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local viewer = require("rfc-browser.ui.viewer")
local doc = {
    number = 9999,
    format = "xml",
    meta = { title = "Sample RFC" },
    ast = ast.parse(parser.parse(t.fixture(root, "sample.xml"))),
}
local body_buf = viewer.show(doc, {})
local body_state = viewer.states[body_buf]

-- m でブックマークを追加
vim.api.nvim_set_current_win(body_state.body_win)
press("m")
t.eq(store.is_bookmarked(9999), true, "bookmark added from viewer")

-- gh でトップページへ
press("gh")
t.ok(not vim.api.nvim_win_is_valid(body_state.body_win), "viewer closed by gh")

-- トップページが開いていて、ブックマークが表示されること
local home_buf = nil
for b, st in pairs(home.states) do
    if st.win and vim.api.nvim_win_is_valid(st.win) then
        home_buf = b
    end
end
t.ok(home_buf, "home opened from viewer")
local home_state = home.states[home_buf]
t.ok(find_line(home_state.lines, "RFC 9999"), "bookmark shown on home")
home.close(home_buf)

-- 後片付け
vim.fn.delete(vim.fs.dirname(state_file), "rf")

-- :RFCBrowser 単体でトップページが開くこと
vim.cmd("runtime! plugin/rfc-browser.lua")
vim.cmd("RFCBrowser")
t.eq(vim.bo.filetype, "rfc-home", "bare command opens home")
press("q")

print("home_test: ok")
