-- XMLパーサのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local xml = require("rfc-browser.xml.parser")

local doc = xml.parse([==[<?xml version="1.0"?>
<!-- コメント -->
<rfc number="9110" foo='bar' xml:lang="en">
  <title>A &amp; B &#65; &#x42;</title>
  <empty/>
  <data><![CDATA[<raw> & stuff]]></data>
  <nested><child>text</child></nested>
</rfc>]==])

t.eq(doc.name, "rfc", "root name")
t.eq(doc.attrs.number, "9110", "number attr")
t.eq(doc.attrs.foo, "bar", "single quoted attr")
t.eq(doc.attrs["xml:lang"], "en", "namespaced attr")
t.eq(xml.trimmed_text(xml.child(doc, "title")), "A & B A B", "entity decode")
t.ok(xml.child(doc, "empty"), "self closing")
t.eq(xml.text(xml.child(doc, "data")), "<raw> & stuff", "cdata")
t.eq(xml.trimmed_text(xml.child(xml.child(doc, "nested"), "child")), "text", "nested")

-- ストリーミング抽出
local entries = {}
xml.each_element([==[<root><item><id>1</id></item><item><id>2</id></item><item-x/></root>]==], "item", function(fragment)
    entries[#entries + 1] = fragment
end)
t.eq(#entries, 2, "each_element count")
t.contains(entries[1], "<id>1</id>", "fragment content")

print("xml_parser_test: ok")
