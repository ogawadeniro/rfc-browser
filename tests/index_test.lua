-- rfc-index.xml 解析のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local index = require("rfc-browser.core.index")

local raw = t.fixture(root, "rfc-index-sample.xml")
local map, count = index.parse(raw)

t.eq(count, 2, "entry count")

local rfc1 = map["1"]
t.ok(rfc1, "RFC1 exists")
t.eq(rfc1.title, "Host Software", "RFC1 title")
t.eq(rfc1.year, 1969, "RFC1 year")
t.eq(rfc1.month, 4, "RFC1 month")
t.eq(rfc1.date, "1969-04", "RFC1 date")
t.eq(rfc1.has_xml, false, "RFC1 has_xml")
t.eq(#rfc1.authors, 1, "RFC1 authors")

local rfc9110 = map["9110"]
t.ok(rfc9110, "RFC9110 exists")
t.eq(rfc9110.title, "HTTP Semantics", "RFC9110 title")
t.eq(rfc9110.has_xml, true, "RFC9110 has_xml")
t.eq(rfc9110.status, "INTERNET STANDARD", "RFC9110 status")
t.eq(rfc9110.stream, "IETF", "RFC9110 stream")
t.eq(rfc9110.wg, "httpbis", "RFC9110 wg")
t.eq(#rfc9110.authors, 3, "RFC9110 authors")
t.eq(rfc9110.obsoletes[1], "RFC2818", "RFC9110 obsoletes")
t.eq(rfc9110.updates[1], "RFC3864", "RFC9110 updates")

-- 検索: 読み込んだエントリを対象にする
index._set(map)

local exact = index.search("9110")
t.eq(#exact, 1, "search exact count")
t.eq(exact[1].number, 9110, "search exact number")

local prefixed = index.search("RFC9110")
t.eq(prefixed[1].number, 9110, "search RFC prefix")

local by_title = index.search("http semantics")
t.eq(by_title[1].number, 9110, "search title words")

local by_partial = index.search("host")
t.eq(by_partial[1].number, 1, "search partial title")

local no_hit = index.search("does-not-exist")
t.eq(#no_hit, 0, "search no hit")

local limited = index.search("9", 1)
t.eq(#limited, 1, "search limit")

-- メタデータ接頭辞検索
local by_author = index.search("author:fielding")
t.eq(#by_author, 1, "author prefix count")
t.eq(by_author[1].number, 9110, "author prefix number")
t.eq(index.search('author:"R. Fielding"')[1].number, 9110, "quoted author prefix")
t.eq(index.search("authors:fielding")[1].number, 9110, "authors alias")
t.eq(index.search("wg:httpbis")[1].number, 9110, "wg prefix")
t.eq(index.search("area:wit")[1].number, 9110, "area prefix")
t.eq(index.search("doi:10.17487/RFC9110")[1].number, 9110, "doi prefix")
t.eq(#index.search("author:nobody"), 0, "unknown author")
t.eq(index.search("author:fielding http")[1].number, 9110, "metadata and title")
t.eq(#index.search("author:fielding zzz"), 0, "metadata and missing title")
t.eq(index.search("author:fielding 9110")[1].number, 9110, "metadata and number")
t.eq(#index.search("author:fielding 9111"), 0, "metadata and other number")
t.eq(#index.search("zzz 9110"), 0, "number with missing title")

-- 補完候補の値
local wg_values = index.field_values("wg")
t.eq(#wg_values, 1, "wg candidate count")
t.eq(wg_values[1], "httpbis", "wg candidate value")
t.eq(index.field_values("authors")[1], index.field_values("author")[1], "authors alias")
t.ok(#index.field_values("author") >= 3, "author candidates")
t.eq(index.field_values("area")[1], "wit", "area candidate")
t.eq(#index.field_values("unknown"), 0, "unknown field has no candidates")

-- ステータスで絞り込む
local standard = index.search("http", nil, { status = "INTERNET STANDARD" })
t.eq(#standard, 1, "status filter count")
t.eq(standard[1].number, 9110, "status filter number")
local unknown = index.search("http", nil, { status = "UNKNOWN" })
t.eq(#unknown, 0, "status filter no hit")
local statuses = index.statuses()
t.eq(statuses[1], "INTERNET STANDARD", "status list first")
t.eq(statuses[2], "UNKNOWN", "status list second")

-- 複数ステータス・ストリーム・廃止済みフィルター
index._set({
    ["9110"] = { number = 9110, title = "HTTP Semantics", status = "INTERNET STANDARD", stream = "IETF" },
    ["9111"] = { number = 9111, title = "HTTP/1.1", status = "PROPOSED STANDARD", stream = "IETF" },
    ["783"] = {
        number = 783,
        title = "TFTP Protocol",
        status = "UNKNOWN",
        stream = "Legacy",
        obsoleted_by = { "RFC1350" },
    },
    ["2119"] = { number = 2119, title = "Key words", status = "BEST CURRENT PRACTICE", stream = "IETF" },
})

local multi_status = index.search("http", nil, {
    statuses = { "INTERNET STANDARD", "PROPOSED STANDARD" },
})
t.eq(#multi_status, 2, "multiple status filter")
local legacy = index.search("tftp", nil, { streams = { "Legacy" } })
t.eq(legacy[1].number, 783, "stream filter")
local no_obsolete = index.search("tftp", nil, { hide_obsoleted = true })
t.eq(#no_obsolete, 0, "hide obsoleted")
local and_filter = index.search("http", nil, {
    statuses = { "INTERNET STANDARD" },
    streams = { "Legacy" },
})
t.eq(#and_filter, 0, "filters are ANDed across categories")
local stream_list = index.streams()
t.eq(stream_list[1], "IETF", "stream list first")
t.eq(stream_list[2], "Legacy", "stream list second")

-- あいまい検索
index._set({
    ["9110"] = { number = 9110, title = "HTTP Semantics", status = "INTERNET STANDARD", stream = "IETF" },
    ["9999"] = { number = 9999, title = "Everything about HTTP", status = "INFORMATIONAL", stream = "IETF" },
})
local fuzzy_sub = index.search("htsem")
t.eq(fuzzy_sub[1].number, 9110, "fuzzy subsequence search")
local fuzzy_word = index.search("seman")
t.eq(fuzzy_word[1].number, 9110, "fuzzy word search")
local ranked = index.search("http")
t.eq(ranked[1].number, 9110, "fuzzy ranks prefix match first")
t.eq(ranked[2].number, 9999, "fuzzy keeps inner match after prefix")
local fuzzy_none = index.search("zzzz")
t.eq(#fuzzy_none, 0, "fuzzy no hit")

print("index_test: ok")
