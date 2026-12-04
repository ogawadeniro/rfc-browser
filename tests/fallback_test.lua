-- 本文フォーマットのフォールバック順テスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")

local config = require("rfc-browser.config")
local cache_dir = vim.fn.tempname()
config.setup({ cache_dir = cache_dir })

local index = require("rfc-browser.core.index")
local rfc = require("rfc-browser.core.rfc")
local fetch = require("rfc-browser.core.fetch")

local sample_html = t.fixture(root, "sample.html")
local sample_txt = t.fixture(root, "sample.txt")
local htmlized = "<html><body><pre>RFC 9999 plain html text</pre></body></html>"

local original_fetch = fetch.fetch
local calls = {}
local responses = {}

fetch.fetch = function(url, cb)
    local format = url:match("%.(%w+)$")
    calls[#calls + 1] = format
    local response = responses[format]
    if type(response) == "table" and response.error then
        cb(response.error, nil)
    else
        cb(nil, response)
    end
end

local function load(meta)
    index._set({ ["9999"] = meta })
    calls = {}
    local doc, err
    rfc.load(9999, {}, function(e, d)
        err = e
        doc = d
    end)
    return doc, err
end

-- HTMLのみ: HTMLを使う
responses = { html = sample_html }
local doc, err = load({
    number = 9999,
    title = "Sample",
    formats = { HTML = true },
})
t.eq(err, nil, "html only error")
t.eq(doc.format, "html", "html only format")
t.eq(calls[1], "html", "html only request")

-- XML優先: XMLが失敗したらHTMLへ
responses = { xml = { error = "not found" }, html = sample_html }
doc, err = load({
    number = 9999,
    title = "Sample",
    formats = { XML = true, HTML = true },
})
t.eq(err, nil, "xml fallback error")
t.eq(doc.format, "html", "xml fallback format")
t.eq(calls[1], "xml", "xml first")
t.eq(calls[2], "html", "html second")

-- HTMLが構造化されていなければTXTへ
responses = { html = htmlized, txt = sample_txt }
doc, err = load({
    number = 9999,
    title = "Sample",
    formats = { HTML = true, TXT = true },
})
t.eq(err, nil, "txt fallback error")
t.eq(doc.format, "txt", "txt fallback format")
t.eq(calls[1], "html", "html tried first")
t.eq(calls[2], "txt", "txt tried second")

fetch.fetch = original_fetch
vim.fn.delete(cache_dir, "rf")

print("fallback_test: ok")
