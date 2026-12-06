-- RFC番号から本文を取得し、解析済みのドキュメントを返すモジュール
local config = require("rfc-browser.config")
local index = require("rfc-browser.core.index")
local fetch = require("rfc-browser.core.fetch")
local cache = require("rfc-browser.core.cache")
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local html_ast = require("rfc-browser.html.ast")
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
    elseif format == "html" then
        return config.options.html_url(number)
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
    elseif format == "html" then
        doc.ast = html_ast.parse(raw, meta)
        doc.ast.number = doc.ast.number or number
    end
    return doc
end

-- フォールバック順を決める
-- XMLは節・参照・図表の情報がHTMLより豊富なので、XMLを優先する
local function format_order(meta, requested)
    if requested then
        return { requested }
    end
    if meta and meta.formats and meta.formats.XML then
        return { "xml", "html", "txt" }
    end
    if meta and meta.formats and meta.formats.HTML then
        return { "html", "txt" }
    end
    return { "txt" }
end

-- 本文を取得してドキュメント化する
function M.load(number, opts, cb)
    opts = opts or {}

    -- index からメタデータを取得（失敗しても本文取得は続行する）
    index.ensure(function(_, entries)
        local meta = entries and entries[tostring(number)] or nil
        local formats = format_order(meta, opts.format)
        local errors = {}

        local function try(index)
            local format = formats[index]
            if not format then
                local message = ("Failed to fetch RFC%d"):format(number)
                if #errors > 0 then
                    message = message .. ": " .. table.concat(errors, " / ")
                end
                return cb(message, nil)
            end

            local function finish(raw, from_cache)
                local ok, doc = pcall(build_document, number, meta, format, raw, from_cache)
                if not ok then
                    errors[#errors + 1] = format .. " parse failed: " .. tostring(doc)
                    return try(index + 1)
                end
                cb(nil, doc)
            end

            -- ユーザーが明示的に保存したキャッシュは常に使う
            local cached = cache.read(body_key(number, format))
            if cached then
                return finish(cached, true)
            end

            -- キャッシュがなければ取得する。取得だけでは保存しない
            fetch.fetch(body_url(number, format), function(err, raw)
                if err then
                    errors[#errors + 1] = format .. ": " .. tostring(err)
                    return try(index + 1)
                end
                finish(raw, false)
            end)
        end

        try(1)
    end)
end

-- 本文のキャッシュが存在するか
function M.has_body_cache(doc)
    if not doc or not doc.cache_key then
        return false
    end
    return cache.exists(doc.cache_key)
end

-- 指定したRFC番号の本文キャッシュがあるか
function M.has_body_cache_for(number)
    for _, format in ipairs({ "xml", "html", "txt" }) do
        if cache.exists(body_key(number, format)) then
            return true
        end
    end
    return false
end

-- 指定したRFC番号の本文キャッシュをすべて削除する
function M.clear_body_cache(number)
    local removed = false
    for _, format in ipairs({ "xml", "html", "txt" }) do
        local key = body_key(number, format)
        if cache.exists(key) then
            cache.remove(key)
            removed = true
        end
    end
    return removed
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
    elseif doc.format == "html" then
        if doc.ast.preformatted_text then
            -- HTML化テキストは中身をTXTと同じように整形する
            return render_txt.render({
                number = doc.number,
                meta = doc.meta,
                raw = doc.ast.preformatted_text,
            }, opts)
        end
        return render_text.render(doc.ast, opts)
    end
    return render_txt.render(doc, opts)
end

return M
