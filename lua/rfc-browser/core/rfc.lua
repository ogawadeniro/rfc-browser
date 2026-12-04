-- RFC番号から本文を取得し、解析済みのドキュメントを返すモジュール
local config = require("rfc-browser.config")
local index = require("rfc-browser.core.index")
local fetch = require("rfc-browser.core.fetch")
local cache = require("rfc-browser.core.cache")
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
local function build_document(number, meta, format, raw, from_cache)
    local doc = {
        number = number,
        meta = meta,
        format = format,
        raw = raw,
        -- キャッシュから読んだかどうか（タイトル表示などに使う）
        from_cache = from_cache or false,
        -- この本文のキャッシュキー
        cache_key = body_key(number, format),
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

        local load_body

        -- 取得した本文をドキュメントにして返す
        local function finish(format, raw, from_cache, can_fallback)
            local ok, doc = pcall(build_document, number, meta, format, raw, from_cache)
            if not ok then
                if can_fallback then
                    return load_body("txt", false)
                end
                return cb(("RFC%d の本文の解析に失敗しました: %s"):format(number, tostring(doc)), nil)
            end
            cb(nil, doc)
        end

        load_body = function(format, can_fallback)
            local key = body_key(number, format)

            -- ユーザーが明示的に保存したキャッシュは常に使う
            local cached = cache.read(key)
            if cached then
                return finish(format, cached, true, can_fallback)
            end

            -- キャッシュがなければ取得する。取得だけでは保存しない
            fetch.fetch(body_url(number, format), function(err, raw)
                if err then
                    if can_fallback then
                        return load_body("txt", false)
                    end
                    return cb(("RFC%d の取得に失敗しました: %s"):format(number, err), nil)
                end
                finish(format, raw, false, can_fallback)
            end)
        end

        load_body(preferred, allow_fallback)
    end)
end

-- 本文のキャッシュが存在するか
function M.has_body_cache(doc)
    if not doc or not doc.cache_key then
        return false
    end
    return cache.exists(doc.cache_key)
end

-- 現在の本文をキャッシュへ保存する
function M.cache_body(doc)
    if not doc or not doc.cache_key or not doc.raw then
        return false
    end
    if not cache.write(doc.cache_key, doc.raw) then
        return false
    end
    doc.from_cache = true
    return true
end

-- 現在の本文のキャッシュを削除する
function M.uncache_body(doc)
    if not doc or not doc.cache_key then
        return false
    end
    cache.remove(doc.cache_key)
    doc.from_cache = false
    return true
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
