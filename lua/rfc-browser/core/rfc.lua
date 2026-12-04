-- RFC番号から本文を取得し、解析済みのドキュメントを返すモジュール
local config = require("rfc-browser.config")
local index = require("rfc-browser.core.index")
local fetch = require("rfc-browser.core.fetch")
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local render_text = require("rfc-browser.render.text")
local render_txt = require("rfc-browser.render.txt")

local M = {}

-- キャッシュキーを組み立てる
local function body_key(number, format)
    return format .. "/rfc" .. number .. "." .. format
end

-- 本文のURLを返す
local function body_url(number, format)
    if format == "xml" then
        return config.options.xml_url(number)
    end
    return config.options.txt_url(number)
end

-- 取得した本文からドキュメントを組み立てる
local function build_document(number, meta, format, raw)
    local doc = {
        number = number,
        meta = meta,
        format = format,
        raw = raw,
    }
    if format == "xml" then
        local root = parser.parse(raw)
        doc.ast = ast.parse(root)
    end
    return doc
end

-- 本文を取得してドキュメント化する
function M.load(number, opts, cb)
    opts = opts or {}

    -- index からメタデータを取得（失敗しても本文取得は続行する）
    index.ensure(function(_, entries)
        local meta = entries and entries[tostring(number)] or nil

        -- 明示指定がなければ、XMLの有無で形式を決める
        local preferred = opts.format
        local allow_fallback = false
        if not preferred then
            allow_fallback = true
            if meta and meta.formats and meta.formats.XML then
                preferred = "xml"
            elseif meta then
                preferred = "txt"
            else
                preferred = "xml"
            end
        end

        local function load_body(format, can_fallback)
            fetch.cached(body_key(number, format), body_url(number, format), nil, function(err, raw)
                if err then
                    if can_fallback then
                        return load_body("txt", false)
                    end
                    return cb(("RFC%d の取得に失敗しました: %s"):format(number, err), nil)
                end

                if format == "xml" then
                    local ok, doc = pcall(build_document, number, meta, format, raw)
                    if not ok then
                        if can_fallback then
                            return load_body("txt", false)
                        end
                        return cb(("RFC%d のXML解析に失敗しました: %s"):format(number, tostring(doc)), nil)
                    end
                    return cb(nil, doc)
                end

                local ok, doc = pcall(build_document, number, meta, format, raw)
                if not ok then
                    return cb(("RFC%d の解析に失敗しました: %s"):format(number, tostring(doc)), nil)
                end
                cb(nil, doc)
            end)
        end

        load_body(preferred, allow_fallback)
    end)
end

-- ドキュメントをレンダリングする
function M.render(doc, opts)
    opts = opts or {}
    opts.meta = doc.meta
    if doc.format == "xml" then
        return render_text.render(doc.ast, opts)
    end
    return render_txt.render(doc, opts)
end

return M
