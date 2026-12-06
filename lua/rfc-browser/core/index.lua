-- rfc-index.xml を解析してメタデータを扱うモジュール
local config = require("rfc-browser.config")
local cache = require("rfc-browser.core.cache")
local fetch = require("rfc-browser.core.fetch")
local fuzzy = require("rfc-browser.core.fuzzy")
local xml = require("rfc-browser.xml.parser")

local M = {}

-- キャッシュ形式のバージョン（構造を変えたら上げる）
local SCHEMA_VERSION = 2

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
-- index の取得元メタ情報（ETag など）
local source = nil
-- このセッションで更新チェック済みか
local checked = false
-- 初回読み込み中か
local fetching = false
-- 初回読み込み待ちのコールバック
local waiters = nil
-- index の更新後に呼ぶリスナー
local change_listeners = {}
-- メタデータ候補のキャッシュ（index 更新時に破棄する）
local field_cache = {}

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
local function load_cached()
    local raw = cache.read("index.json")
    if not raw then
        return nil
    end
    local ok, data = pcall(vim.json.decode, raw)
    if not ok or type(data) ~= "table" or type(data.entries) ~= "table" then
        return nil
    end
    -- schema 1 も読めるが、source が無いので次の更新チェックで取り直す
    if data.schema ~= SCHEMA_VERSION and data.schema ~= 1 then
        return nil
    end
    return {
        entries = data.entries,
        source = type(data.source) == "table" and data.source or {},
    }
end

-- レスポンスヘッダから保存用のメタ情報を作る
local function source_from_headers(headers)
    headers = headers or {}
    return {
        etag = headers.etag,
        last_modified = headers["last-modified"],
        updated_at = headers["last-modified"] or os.date("!%Y-%m-%dT%H:%M:%SZ"),
        checked_at = os.time(),
    }
end

-- 更新を購読者へ知らせる
local function notify_change()
    for _, listener in ipairs(change_listeners) do
        pcall(listener)
    end
end

-- 解析済みインデックスをキャッシュへ書き込む
local function save_cache()
    cache.write("index.json", vim.json.encode({
        schema = SCHEMA_VERSION,
        source = source or {},
        entries = entries,
    }))
end

-- index を取得・解析して差し替える
-- cb(err, entries, not_modified)
local function refresh(cb, conditional)
    local headers = {}
    if conditional and source and source.etag then
        headers["If-None-Match"] = source.etag
    end

    fetch.request(config.options.index_url, { headers = headers }, function(err, body, status, response_headers)
        if err then
            return cb(err, nil, false)
        end

        -- 変更なし。ETag だけ更新しておく
        if status == 304 then
            source = source or {}
            if response_headers and response_headers.etag then
                source.etag = response_headers.etag
            end
            source.checked_at = os.time()
            save_cache()
            cb(nil, entries, true)
            notify_change()
            return
        end

        if not body then
            return cb(("Failed to fetch the index (HTTP %s)"):format(tostring(status)), nil, false)
        end

        local ok, map = pcall(M.parse, body)
        if not ok then
            return cb("Failed to parse index.xml: " .. tostring(map), nil, false)
        end

        entries = map
        field_cache = {}
        source = source_from_headers(response_headers)
        save_cache()
        cb(nil, entries, false)
        notify_change()
    end)
end

-- キャッシュを使いながら、裏で index の更新を確認する
local function check_update()
    if checked then
        return
    end
    checked = true

    -- 通信できなければキャッシュのまま（通知も出さない）
    refresh(function() end, true)
end

-- index を必ず使える状態にする。cb(err, entries)
function M.ensure(cb)
    if entries then
        return cb(nil, entries)
    end

    -- 初回取得中なら完了を待つ
    if fetching then
        waiters = waiters or {}
        waiters[#waiters + 1] = cb
        return
    end

    -- キャッシュがあれば即座に使う
    local cached = load_cached()
    if cached then
        entries = cached.entries
        field_cache = {}
        source = cached.source
        cb(nil, entries)
        check_update()
        return
    end

    -- キャッシュがなければ取得を待つ
    fetching = true
    refresh(function(err, map)
        fetching = false
        local queued = waiters or {}
        waiters = nil
        cb(err, map)
        for _, waiter in ipairs(queued) do
            waiter(err, map)
        end
    end, false)
end

-- 読み込み済みのメタデータを返す
function M.get(number)
    if not entries then
        return nil
    end
    return entries[tostring(number)]
end

-- index が読み込み済みかどうか
function M.is_ready()
    return entries ~= nil
end

-- index の更新情報を返す
function M.metadata()
    local updated_at = source and source.updated_at or nil
    local checked_at = source and source.checked_at or nil
    -- source が無い古いキャッシュでは index.json の mtime を使う
    if not updated_at then
        local stat = vim.uv.fs_stat(cache.path("index.json"))
        if stat then
            updated_at = os.date("!%Y-%m-%dT%H:%M:%SZ", stat.mtime.sec)
        end
    end
    return {
        updated_at = updated_at,
        checked_at = checked_at,
    }
end

-- index の更新を購読する。戻り値は購読解除関数
function M.on_change(listener)
    change_listeners[#change_listeners + 1] = listener
    return function()
        for i, item in ipairs(change_listeners) do
            if item == listener then
                table.remove(change_listeners, i)
                return
            end
        end
    end
end

-- doc-id 文字列からRFC番号を取り出す
local function doc_number(value)
    return tonumber(tostring(value or ""):match("(%d+)"))
end

-- 関連RFCを返す（自分が廃止・更新する相手と、自分を廃止・更新した相手）
function M.related(number)
    local out = { obsoletes = {}, updates = {}, obsoleted_by = {}, updated_by = {} }
    if not entries then
        return out
    end
    local target = entries[tostring(number)]
    if not target then
        return out
    end

    local seen = { obsoletes = {}, updates = {}, obsoleted_by = {}, updated_by = {} }
    local function add(key, value)
        local n = doc_number(value)
        if n and not seen[key][n] then
            seen[key][n] = true
            out[key][#out[key] + 1] = n
        end
    end

    for _, doc in ipairs(target.obsoletes or {}) do
        add("obsoletes", doc)
    end
    for _, doc in ipairs(target.updates or {}) do
        add("updates", doc)
    end
    for _, doc in ipairs(target.obsoleted_by or {}) do
        add("obsoleted_by", doc)
    end
    for _, doc in ipairs(target.updated_by or {}) do
        add("updated_by", doc)
    end

    -- 逆参照が index に無い場合に備えて全エントリから計算する
    local target_id = target.doc_id or ("RFC" .. tostring(number))
    for _, entry in pairs(entries) do
        if entry.number ~= number then
            for _, doc in ipairs(entry.obsoletes or {}) do
                if doc == target_id then
                    add("obsoleted_by", entry.number)
                end
            end
            for _, doc in ipairs(entry.updates or {}) do
                if doc == target_id then
                    add("updated_by", entry.number)
                end
            end
        end
    end

    for _, key in ipairs({ "obsoletes", "updates", "obsoleted_by", "updated_by" }) do
        table.sort(out[key])
    end
    return out
end

-- 値の一覧を大文字キーの集合へ変換する
local function value_set(values)
    local set = {}
    if type(values) ~= "table" then
        return set
    end
    for _, value in ipairs(values) do
        if value and value ~= "" then
            set[tostring(value):upper()] = true
        end
    end
    return set
end

-- エントリのステータスを返す
local function entry_status(entry)
    local status = entry.status
    if not status or status == "" then
        status = entry.current_status
    end
    return status
end

-- エントリが廃止済みか
local function is_obsoleted(entry)
    return type(entry.obsoleted_by) == "table" and #entry.obsoleted_by > 0
end

-- 利用可能なRFCステータス一覧を返す
function M.statuses()
    if not entries then
        return {}
    end
    local seen = {}
    local out = {}
    for _, entry in pairs(entries) do
        local status = entry_status(entry)
        if status and status ~= "" and not seen[status] then
            seen[status] = true
            out[#out + 1] = status
        end
    end
    table.sort(out)
    return out
end

-- 利用可能なRFCストリーム一覧を返す
function M.streams()
    if not entries then
        return {}
    end
    local seen = {}
    local out = {}
    for _, entry in pairs(entries) do
        local stream = entry.stream
        if stream and stream ~= "" and not seen[stream] then
            seen[stream] = true
            out[#out + 1] = stream
        end
    end
    table.sort(out)
    return out
end

-- メタデータ検索で使う接頭辞と値の取得
local SEARCH_FIELDS = {
    author = function(entry)
        if type(entry.authors) ~= "table" then
            return ""
        end
        return table.concat(entry.authors, ", ")
    end,
    area = function(entry)
        return entry.area or ""
    end,
    wg = function(entry)
        return entry.wg or ""
    end,
    doi = function(entry)
        return entry.doi or ""
    end,
}
SEARCH_FIELDS.authors = SEARCH_FIELDS.author

-- 補完候補に使う値の取得
local FIELD_VALUES = {
    author = function(entry)
        return entry.authors or {}
    end,
    area = function(entry)
        return entry.area or ""
    end,
    wg = function(entry)
        return entry.wg or ""
    end,
    doi = function(entry)
        return entry.doi or ""
    end,
}
FIELD_VALUES.authors = FIELD_VALUES.author

-- 指定したメタデータのユニークな候補一覧を返す
function M.field_values(field)
    field = tostring(field or ""):lower()
    if field == "authors" then
        field = "author"
    end
    local getter = FIELD_VALUES[field]
    if not getter or not entries then
        return {}
    end
    if field_cache[field] then
        return field_cache[field]
    end

    local seen = {}
    local out = {}
    local function add(value)
        value = tostring(value or "")
        if value == "" then
            return
        end
        local key = value:lower()
        if not seen[key] then
            seen[key] = true
            out[#out + 1] = value
        end
    end

    for _, entry in pairs(entries) do
        local value = getter(entry)
        if type(value) == "table" then
            for _, item in ipairs(value) do
                add(item)
            end
        else
            add(value)
        end
    end
    table.sort(out)
    field_cache[field] = out
    return out
end

-- ダブルクォートを考慮してクエリをトークンへ分割する
local function tokenize_query(q)
    local tokens, buf, quoted = {}, {}, false
    for i = 1, #q do
        local c = q:sub(i, i)
        if c == '"' then
            quoted = not quoted
        elseif not quoted and c:match("%s") then
            if #buf > 0 then
                tokens[#tokens + 1] = table.concat(buf)
                buf = {}
            end
        else
            buf[#buf + 1] = c
        end
    end
    if #buf > 0 then
        tokens[#tokens + 1] = table.concat(buf)
    end
    return tokens
end

-- クエリをメタデータ条件・タイトル語・番号へ分解する
local function parse_query(q)
    local parts = { fields = {}, text = {}, numbers = {} }
    for _, raw in ipairs(tokenize_query(q)) do
        local token = raw:gsub("^[Rr][Ff][Cc]%s*", "")
        if token ~= "" then
            local name, value = token:match("^([%a][%w_-]*):(.*)$")
            local field = name and name:lower()
            if field and SEARCH_FIELDS[field] and value ~= "" then
                parts.fields[#parts.fields + 1] = { name = field, value = value:lower() }
            elseif token:match("^%d+$") then
                parts.numbers[#parts.numbers + 1] = token
            else
                parts.text[#parts.text + 1] = token
            end
        end
    end
    return parts
end

-- クエリの分解結果を返す（ハイライト表示用）
function M.query_parts(query)
    local q = vim.trim(tostring(query or "")):gsub("^[Rr][Ff][Cc]%s*", "")
    return parse_query(q)
end

-- クエリに一致するエントリを検索する
-- 数字ならRFC番号、それ以外はタイトルの単語一致で探す
-- opts.statuses: ステータスの配列（OR）
-- opts.streams: ストリームの配列（OR）
-- opts.hide_obsoleted: 廃止済みを除外する
function M.search(query, limit, opts)
    if not entries then
        return {}
    end
    opts = opts or {}
    local statuses = value_set(opts.statuses)
    if opts.status and opts.status ~= "" then
        statuses[tostring(opts.status):upper()] = true
    end
    local streams = value_set(opts.streams)
    local hide_obsoleted = opts.hide_obsoleted == true

    local q = vim.trim(tostring(query or ""))
    if q == "" then
        return {}
    end
    -- "RFC9110" のような入力を番号として扱えるようにする
    q = q:gsub("^[Rr][Ff][Cc]%s*", "")
    if q == "" then
        return {}
    end

    local parts = parse_query(q)
    if #parts.fields == 0 and #parts.text == 0 and #parts.numbers == 0 then
        return {}
    end

    local function matches(entry)
        if next(statuses) then
            local status = entry_status(entry)
            if not status or not statuses[status:upper()] then
                return false
            end
        end
        if next(streams) then
            local stream = entry.stream or ""
            if not streams[stream:upper()] then
                return false
            end
        end
        if hide_obsoleted and is_obsoleted(entry) then
            return false
        end
        -- メタデータ接頭辞の条件
        for _, filter in ipairs(parts.fields) do
            local value = SEARCH_FIELDS[filter.name](entry) or ""
            if not tostring(value):lower():find(filter.value, 1, true) then
                return false
            end
        end
        -- 番号の前方一致条件
        for _, number in ipairs(parts.numbers) do
            if tostring(entry.number):sub(1, #number) ~= number then
                return false
            end
        end
        return true
    end

    limit = limit or 30
    local results = {}
    local seen = {}
    local text_query = table.concat(parts.text, " ")

    -- 完全一致の番号は最優先
    if #parts.numbers == 1 then
        local exact = entries[parts.numbers[1]]
        local text_ok = text_query == ""
            or fuzzy.match_query(text_query, exact and exact.title or "") ~= nil
        if exact and text_ok and matches(exact) then
            results[#results + 1] = exact
            seen[exact.number] = true
        end
    end

    local list = {}
    if text_query == "" then
        -- 番号・メタデータだけの検索
        for _, entry in pairs(entries) do
            if not seen[entry.number] and matches(entry) then
                list[#list + 1] = entry
            end
        end
        if #parts.numbers > 0 then
            -- 桁数が近い順、同じなら番号順
            table.sort(list, function(a, b)
                local la = #tostring(a.number)
                local lb = #tostring(b.number)
                if la ~= lb then
                    return la < lb
                end
                return a.number < b.number
            end)
        else
            table.sort(list, function(a, b)
                return a.number < b.number
            end)
        end
    else
        -- まず粗いスコアで候補を絞り、上位だけ精密スコアで並べ替える
        local candidates = {}
        for _, entry in pairs(entries) do
            if not seen[entry.number] and matches(entry) then
                local coarse = fuzzy.coarse_match_query(text_query, entry.title or "")
                if coarse then
                    candidates[#candidates + 1] = { entry = entry, coarse = coarse }
                end
            end
        end
        table.sort(candidates, function(a, b)
            if a.coarse ~= b.coarse then
                return a.coarse > b.coarse
            end
            return a.entry.number < b.entry.number
        end)

        -- 精密スコアを計算する候補数は limit より十分多く取る
        local refine_count = math.min(#candidates, math.max(limit * 16, 200))
        local refined = {}
        for index = 1, refine_count do
            local entry = candidates[index].entry
            local score = fuzzy.match_query(text_query, entry.title or "")
            if score then
                refined[#refined + 1] = { entry = entry, score = score }
            end
        end
        -- スコアが同じならRFC番号の小さい方を先にする
        table.sort(refined, function(a, b)
            if a.score ~= b.score then
                return a.score > b.score
            end
            return a.entry.number < b.entry.number
        end)
        for _, item in ipairs(refined) do
            list[#list + 1] = item.entry
        end
    end

    for _, entry in ipairs(list) do
        if #results >= limit then
            break
        end
        results[#results + 1] = entry
    end
    return results
end

-- テスト用に内部状態をリセットする
function M._reset()
    entries = nil
    source = nil
    checked = false
    fetching = false
    waiters = nil
    change_listeners = {}
    field_cache = {}
end

-- テスト用に index の更新情報を設定する
function M._set_source(value)
    source = value
end

-- テスト用に更新通知を発火する
function M._notify_change()
    notify_change()
end

-- テスト用にエントリを直接設定する
function M._set(map)
    entries = map
    field_cache = {}
end

return M
