-- 本文キャッシュと確認プロンプトのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")

local config = require("rfc-browser.config")
local cache_dir = vim.fn.tempname()
config.setup({ cache_dir = cache_dir })

local cache = require("rfc-browser.core.cache")
local index = require("rfc-browser.core.index")
local rfc = require("rfc-browser.core.rfc")
local fetch = require("rfc-browser.core.fetch")
local viewer = require("rfc-browser.ui.viewer")
local actions = require("rfc-browser.ui.actions")

local sample = t.fixture(root, "sample.xml")
index._set({
    ["9999"] = { number = 9999, title = "Sample RFC", formats = { XML = true } },
})

-- ヘッダ解析の確認
local headers = fetch.parse_headers("HTTP/2 200\r\nETag: W/\"abc-2\"\r\nLast-Modified: Fri, 04 Dec 2026 00:00:00 GMT\r\n\r\n")
t.eq(headers.etag, "W/\"abc-2\"", "parse etag")
t.eq(headers["last-modified"], "Fri, 04 Dec 2026 00:00:00 GMT", "parse last-modified")

local original_fetch = fetch.fetch
local fetch_calls = 0
fetch.fetch = function(_, cb)
    fetch_calls = fetch_calls + 1
    cb(nil, sample)
end

-- 取得しただけではキャッシュされないこと
local first, first_err
rfc.load(9999, {}, function(err, doc)
    first_err = err
    first = doc
end)
t.eq(first_err, nil, "first load error")
t.eq(fetch_calls, 1, "first load fetches")
t.eq(first.from_cache, false, "first load is not cached")
t.eq(cache.exists("xml/rfc9999.xml"), false, "body is not cached automatically")

-- 明示的に保存するとキャッシュされること
t.eq(rfc.cache_body(first), true, "cache body")
t.eq(cache.exists("xml/rfc9999.xml"), true, "body cache exists")
t.eq(first.from_cache, true, "doc marked as cached")

-- 指定したRFCのキャッシュをまとめて削除できること
cache.write("xml/rfc8888.xml", "xml")
cache.write("txt/rfc8888.txt", "txt")
t.eq(rfc.clear_body_cache(8888), true, "clear body cache")
t.eq(cache.exists("xml/rfc8888.xml"), false, "xml cache cleared")
t.eq(cache.exists("txt/rfc8888.txt"), false, "txt cache cleared")
t.eq(rfc.clear_body_cache(8888), false, "clear missing body cache")

-- 次回は通信せずキャッシュを使うこと
fetch.fetch = function(_, cb)
    fetch_calls = fetch_calls + 1
    cb("offline", nil)
end
local second, second_err
rfc.load(9999, {}, function(err, doc)
    second_err = err
    second = doc
end)
t.eq(second_err, nil, "cached load error")
t.eq(fetch_calls, 1, "cached load does not fetch")
t.eq(second.from_cache, true, "second load uses cache")

-- キャッシュ削除後はキャッシュ扱いにならないこと
rfc.uncache_body(second)
t.eq(cache.exists("xml/rfc9999.xml"), false, "body cache removed")
t.eq(second.from_cache, false, "doc marked as not cached")

-- C キーの確認プロンプトで「はい」を選んだときだけ保存・削除されること
local body_buf = viewer.show(second, {})
local state = viewer.states[body_buf]
local original_confirm = vim.fn.confirm
local prompts = {}
local replies = { 2, 1, 1 }
local call_count = 0

vim.fn.confirm = function(prompt, _, _)
    call_count = call_count + 1
    prompts[call_count] = prompt
    return replies[call_count]
end

-- いいえでは保存しない
actions.toggle_cache(body_buf)
t.eq(call_count, 1, "confirm shown")
t.ok(prompts[1]:find("Cache the body", 1, true), "cache confirm prompt")
t.eq(cache.exists("xml/rfc9999.xml"), false, "no cache on cancel")

-- はいで保存する
actions.toggle_cache(body_buf)
t.eq(call_count, 2, "second confirm shown")
t.eq(cache.exists("xml/rfc9999.xml"), true, "cache saved on yes")
t.ok(second.from_cache, "doc cached after yes")
local title = vim.api.nvim_win_get_config(state.body_win).title
local title_text = ""
for _, chunk in ipairs(title or {}) do
    title_text = title_text .. tostring(chunk[1] or "")
end
t.ok(title_text:find("󰆓", 1, true), "cache icon in title")
t.ok(title_text:find("[XML]", 1, true), "source format in title")

-- はいで削除する
actions.toggle_cache(body_buf)
t.eq(call_count, 3, "delete confirm shown")
t.ok(prompts[3]:find("Remove the cached body", 1, true), "delete confirm prompt")
t.eq(cache.exists("xml/rfc9999.xml"), false, "cache deleted on yes")

vim.fn.confirm = original_confirm
viewer.close(body_buf)
fetch.fetch = original_fetch
vim.fn.delete(cache_dir, "rf")

print("cache_test: ok")
