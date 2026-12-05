-- index の ETag 更新チェックとキャッシュフォールバックのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")

local config = require("rfc-browser.config")
local cache_dir = vim.fn.tempname()
config.setup({
    cache_dir = cache_dir,
    index_url = "https://example.test/rfc-index.xml",
})

local cache = require("rfc-browser.core.cache")
local index = require("rfc-browser.core.index")
local fetch = require("rfc-browser.core.fetch")

local original_request = fetch.request
local calls = {}

-- キャッシュ済み index を用意する
local function write_cache(etag)
    cache.write("index.json", vim.json.encode({
        schema = 2,
        source = { etag = etag },
        entries = {
            ["1"] = { number = 1, title = "Host Software" },
        },
    }))
end

-- キャッシュを読み、If-None-Match で 304 が返る場合
write_cache("W/\"v1\"")
index._reset()
calls = {}
fetch.request = function(url, opts, cb)
    calls[#calls + 1] = { url = url, headers = opts.headers or {} }
    cb(nil, nil, 304, { etag = "W/\"v1\"" })
end

local entries, ensure_err
index.ensure(function(err, map)
    ensure_err = err
    entries = map
end)
t.eq(ensure_err, nil, "cached ensure error")
t.eq(entries["1"].title, "Host Software", "cached entries")
t.eq(#calls, 1, "one conditional request")
t.eq(calls[1].headers["If-None-Match"], "W/\"v1\"", "If-None-Match sent")
local saved = vim.json.decode(cache.read("index.json"))
t.eq(saved.source.etag, "W/\"v1\"", "etag kept in cache")

-- キャッシュがなく、200 で index を取得する場合
index._reset()
cache.remove("index.json")
calls = {}
local sample = t.fixture(root, "rfc-index-sample.xml")
fetch.request = function(url, opts, cb)
    calls[#calls + 1] = { url = url, headers = opts.headers or {} }
    cb(nil, sample, 200, { etag = "W/\"v2\"" })
end

entries, ensure_err = nil, nil
index.ensure(function(err, map)
    ensure_err = err
    entries = map
end)
t.eq(ensure_err, nil, "fresh ensure error")
t.eq(entries["9110"].title, "HTTP Semantics", "fresh entries")
t.eq(#calls, 1, "one fresh request")
t.eq(calls[1].headers["If-None-Match"], nil, "no conditional header without cache")
saved = vim.json.decode(cache.read("index.json"))
t.eq(saved.source.etag, "W/\"v2\"", "new etag saved")

-- 通信に失敗してもキャッシュを使うこと
write_cache("W/\"v3\"")
index._reset()
calls = {}
fetch.request = function(url, opts, cb)
    calls[#calls + 1] = { url = url, headers = opts.headers or {} }
    cb("offline", nil, nil, {})
end

entries, ensure_err = nil, nil
index.ensure(function(err, map)
    ensure_err = err
    entries = map
end)
t.eq(ensure_err, nil, "fallback ensure error")
t.eq(entries["1"].title, "Host Software", "fallback entries")
t.eq(calls[1].headers["If-None-Match"], "W/\"v3\"", "fallback conditional header")
t.ok(cache.exists("index.json"), "cache remains after offline")

-- 更新情報の取得と変更通知
write_cache("W/\"v4\"")
index._reset()
index._set_source({
    etag = "W/\"v4\"",
    last_modified = "2026-11-28T10:00:00Z",
    updated_at = "2026-11-28T10:00:00Z",
    checked_at = os.time({ year = 2026, month = 12, day = 5, hour = 12 }),
})
local meta = index.metadata()
t.eq(meta.updated_at, "2026-11-28T10:00:00Z", "metadata updated_at")
t.eq(meta.checked_at, os.time({ year = 2026, month = 12, day = 5, hour = 12 }), "metadata checked_at")

local notified = 0
local unsubscribe = index.on_change(function()
    notified = notified + 1
end)
index._notify_change()
t.eq(notified, 1, "change listener notified")
unsubscribe()
index._notify_change()
t.eq(notified, 1, "unsubscribed listener is not called")

-- 更新チェック後にも通知されること
index._reset()
write_cache("W/\"v5\"")
local changed = 0
local off = index.on_change(function()
    changed = changed + 1
end)
fetch.request = function(_, _, cb)
    cb(nil, nil, 304, { etag = "W/\"v5\"" })
end
index.ensure(function() end)
t.ok(changed >= 1, "ensure notifies listeners")
off()

-- source が無いキャッシュは mtime を更新日として使うこと
index._reset()
write_cache("W/\"v6\"")
local fallback = index.metadata()
t.ok(fallback.updated_at, "metadata falls back to cache mtime")
t.eq(fallback.checked_at, nil, "checked_at is nil without source")

fetch.request = original_request
vim.fn.delete(cache_dir, "rf")

print("index_update_test: ok")
