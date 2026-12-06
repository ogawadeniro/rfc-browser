-- ブックマーク・閲覧履歴の保存テスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

-- テスト用の保存先を使う
local state_file = vim.fn.tempname() .. "/state.json"
config.setup({ state_file = state_file, recent_limit = 3 })
local store = require("rfc-browser.core.store")

-- 初期状態は空
t.eq(#store.recent(), 0, "recent empty")
t.eq(#store.bookmarks(), 0, "bookmarks empty")

-- 最近開いたRFCは新しい順に並び、重複は先頭へ移動する
store.add_recent(1, "One")
store.add_recent(2, "Two")
store.add_recent(3, "Three")
local recent = store.recent()
t.eq(#recent, 3, "recent count")
t.eq(recent[1].number, 3, "recent newest first")
t.eq(recent[3].number, 1, "recent oldest last")

store.add_recent(2, "Two again")
recent = store.recent()
t.eq(recent[1].number, 2, "duplicate moves to front")
t.eq(#recent, 3, "duplicate is not doubled")

-- 上限を超えたら古いものから落とす
store.add_recent(4, "Four")
recent = store.recent()
t.eq(#recent, 3, "recent limit")
t.eq(recent[1].number, 4, "limit keeps newest")
t.ok(recent[3].number ~= 1, "limit drops oldest")

-- ブックマークの追加・削除
t.eq(store.toggle_bookmark(9110, "HTTP Semantics"), true, "bookmark added")
t.eq(store.is_bookmarked(9110), true, "is_bookmarked true")
t.eq(store.bookmarks()[1].title, "HTTP Semantics", "bookmark title")
t.eq(store.toggle_bookmark(9110, "HTTP Semantics"), false, "bookmark removed")
t.eq(store.is_bookmarked(9110), false, "is_bookmarked false")

store.toggle_bookmark(2119, "Key words")

-- add/remove は明示的に追加・削除だけを行う
t.eq(store.add_bookmark(1, "One"), true, "add_bookmark")
t.eq(store.add_bookmark(1, "One again"), false, "add_bookmark duplicate")
t.eq(store.remove_bookmark(1), true, "remove_bookmark")
t.eq(store.remove_bookmark(1), false, "remove_bookmark missing")

-- ファイルから読み直しても残っていること
t.eq(store.bookmarks()[1].number, 2119, "bookmark persisted")
t.eq(store.recent()[1].number, 4, "recent persisted")

-- 読書位置の保存
t.eq(store.position(9110), nil, "position empty")
local saved_position = store.set_position(9110, {
    section_index = 3,
    section_label = "3.1",
    line = 42,
})
t.ok(saved_position, "position saved")
t.eq(store.position(9110).line, 42, "position line")
t.eq(store.position(9110).section_index, 3, "position section index")
t.eq(store.position(9110).section_label, "3.1", "position section label")
t.eq(store.positions()["9110"].line, 42, "positions map")
t.eq(store.set_position(9110, { line = 0 }), nil, "invalid position ignored")

-- 壊れたJSONでも空の状態で動くこと
local fd = assert(io.open(state_file, "wb"))
fd:write("{ not json")
fd:close()
t.eq(#store.recent(), 0, "broken json recent")
t.eq(#store.bookmarks(), 0, "broken json bookmarks")

-- 後片付け
vim.fn.delete(vim.fs.dirname(state_file), "rf")

print("store_test: ok")
