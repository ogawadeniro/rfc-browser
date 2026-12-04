-- rfc-index.xml を解析してメタデータを扱うモジュール
local config = require("rfc-browser.config")
local cache = require("rfc-browser.core.cache")
local fetch = require("rfc-browser.core.fetch")
local xml = require("rfc-browser.xml.parser")

local M = {}

-- キャッシュ形式のバージョン（構造を変えたら上げる）
local SCHEMA_VERSION = 1

local MONTHS = {
    january = 1,
    february = 2,
    march = 3,
    april = 4,
    may = 5,
    june = 6,
    july = 7,
    august = 8,
    september = 9,
    october = 10,
    november = 11,
    december = 12,
}

-- 読み込み済みのエントリ（キーは文字列の番号）
local entries = nil

-- doc-id の一覧を返す（obsoletes / updates など）
local function collect_doc_ids(node, name)
    local out = {}
    local holder = xml.child(node, name)
    if not holder then
        return out
    end
    for _, child in ipairs(holder.children) do
        if xml.is_element(child) and child.name == "doc-id" then
            local value = xml.trimmed_text(child)
            if value ~= "" then
                out[#out + 1] = value
            end
        end
    end
    return out
end

-- author 要素から名前を取り出す
local function collect_authors(node)
    local out = {}
    for _, author in ipairs(xml.children(node, "author")) do
        local name = xml.child(author, "name")
        local ascii = xml.child(author, "ascii-name")
        local value = name and xml.trimmed_text(name) or nil
        if not value or value == "" then
            value = ascii and xml.trimmed_text(ascii) or nil
        end
        if value and value ~= "" then
            out[#out + 1] = value
        end
    end
    return out
end

-- format 要素から利用可能なフォーマットを集める
local function collect_formats(node)
    local out = {}
    local holder = xml.child(node, "format")
    if not holder then
        return out
    end
    for _, child in ipairs(holder.children) do
        if xml.is_element(child) and child.name == "file-format" then
            local value = xml.trimmed_text(child):upper()
            if value ~= "" then
                out[value] = true
            end
        end
    end
    return out
end

-- date 要素から年・月を取り出す
local function collect_date(node)
    local date = xml.child(node, "date")
    if not date then
        return nil, nil
    end
    local year = tonumber(xml.trimmed_text(xml.child(date, "year")))
    local month_name = xml.trimmed_text(xml.child(date, "month")):lower()
    local month = MONTHS[month_name]
    return year, month
end

-- 1件の rfc-entry をテーブルへ変換する
local function parse_entry(fragment)
    local node = xml.parse(fragment)
    if not node then
        return nil
    end

    local doc_id = xml.trimmed_text(xml.child(node, "doc-id"))
    local number = tonumber(doc_id:match("^RFC(%d+)$"))
    if not number then
        return nil
    end

    local year, month = collect_date(node)
    local formats = collect_formats(node)

    return {
        number = number,
        doc_id = doc_id,
        title = xml.trimmed_text(xml.child(node, "title")),
        authors = collect_authors(node),
        year = year,
        month = month,
        date = year and (month and ("%d-%02d"):format(year, month) or tostring(year)) or nil,
        formats = formats,
        has_xml = formats.XML == true,
        page_count = tonumber(xml.trimmed_text(xml.child(node, "page-count"))),
        status = xml.trimmed_text(xml.child(node, "publication-status")),
        current_status = xml.trimmed_text(xml.child(node, "current-status")),
        stream = xml.trimmed_text(xml.child(node, "stream")),
        area = xml.trimmed_text(xml.child(node, "area")),
        wg = xml.trimmed_text(xml.child(node, "wg_acronym")),
        doi = xml.trimmed_text(xml.child(node, "doi")),
        errata_url = xml.trimmed_text(xml.child(node, "errata-url")),
        obsoletes = collect_doc_ids(node, "obsoletes"),
        updates = collect_doc_ids(node, "updates"),
        obsoleted_by = collect_doc_ids(node, "obsoleted-by"),
        updated_by = collect_doc_ids(node, "updated-by"),
    }
end

-- index.xml 全体を解析する
function M.parse(xml_text)
    local map = {}
    local count = 0
    local function handle(fragment)
        local entry = parse_entry(fragment)
        if entry then
            map[tostring(entry.number)] = entry
            count = count + 1
        end
    end
    xml.each_element(xml_text, "rfc-entry", handle)
    return map, count
end

-- 解析済みキャッシュを読み込む
local function load_cached(allow_stale)
    local raw = cache.read("index.json")
    if not raw then
        return nil
    end
    local ok, data = pcall(vim.json.decode, raw)
    if not ok or type(data) ~= "table" or data.schema ~= SCHEMA_VERSION then
        return nil
    end
    if not allow_stale then
        local age = cache.age("index.json")
        if age and age > config.options.cache_ttl then
            return nil
        end
    end
    return data.entries
end

-- index を取得・解析して差し替える
local function refresh(cb)
    fetch.cached("index.xml", config.options.index_url, config.options.cache_ttl, function(err, raw)
        if err then
            return cb(err, nil)
        end

        local ok, map = pcall(M.parse, raw)
        if not ok then
            return cb("index.xml の解析に失敗しました: " .. tostring(map), nil)
        end

        entries = map
        cache.write("index.json", vim.json.encode({
            schema = SCHEMA_VERSION,
            entries = entries,
        }))
        cb(nil, entries)
    end)
end

-- index を必ず使える状態にする。cb(err, entries)
function M.ensure(cb)
    if entries then
        return cb(nil, entries)
    end

    -- 新しいキャッシュがあればそのまま使う
    local cached = load_cached(false)
    if cached then
        entries = cached
        return cb(nil, entries)
    end

    -- 古いキャッシュでもあれば即座に使い、裏で更新する
    local stale = load_cached(true)
    if stale then
        entries = stale
        cb(nil, entries)
        refresh(function() end)
        return
    end

    refresh(cb)
end

-- 読み込み済みのメタデータを返す
function M.get(number)
    if not entries then
        return nil
    end
    return entries[tostring(number)]
end

-- テスト用に内部状態をリセットする
function M._reset()
    entries = nil
end

return M
