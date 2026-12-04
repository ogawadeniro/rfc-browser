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

print("index_test: ok")
