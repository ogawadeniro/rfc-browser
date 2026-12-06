-- ブックマークと閲覧履歴を JSON ファイルへ保存するモジュール
local config = require("rfc-browser.config")

local M = {}

-- 保存形式のバージョン（構造を変えたら上げる）
local VERSION = 2

-- 保存先のパスを返す
local function state_path()
    return config.options.state_file
        or (vim.fn.stdpath("data") .. "/rfc-browser/state.json")
end

-- 空の状態を作る
local function empty_state()
    return { version = VERSION, bookmarks = {}, recent = {}, positions = {} }
end

-- 読書位置を安全な形へ整える
local function normalize_position(value)
    if type(value) ~= "table" then
        return nil
    end
    local line = tonumber(value.line)
    if not line or line < 1 then
        return nil
    end
    return {
        section_index = tonumber(value.section_index) or 1,
        section_label = tostring(value.section_label or ""),
        line = math.floor(line),
        ts = tonumber(value.ts) or 0,
    }
end

-- 数値のRFC番号へ正規化する
local function normalize_number(value)
    local number = tonumber(value)
    if not number or number <= 0 then
        return nil
    end
    return math.floor(number)
end

-- 保存データを安全な形へ整える
local function normalize(data)
    if type(data) ~= "table" then
        return empty_state()
    end

    local out = empty_state()
    for _, entry in ipairs(type(data.bookmarks) == "table" and data.bookmarks or {}) do
        local number = normalize_number(entry and entry.number)
        if number then
            out.bookmarks[#out.bookmarks + 1] = {
                number = number,
                title = tostring(entry.title or ""),
            }
        end
    end

    for _, entry in ipairs(type(data.recent) == "table" and data.recent or {}) do
        local number = normalize_number(entry and entry.number)
        if number then
            out.recent[#out.recent + 1] = {
                number = number,
                title = tostring(entry.title or ""),
                ts = tonumber(entry.ts) or 0,
            }
        end
    end

    for key, value in pairs(type(data.positions) == "table" and data.positions or {}) do
        local number = normalize_number(key)
        local position = normalize_position(value)
        if number and position then
            out.positions[tostring(number)] = position
        end
    end

    return out
end

-- 保存データを読み込む（壊れていても空で動く）
function M.load()
    local fd = io.open(state_path(), "rb")
    if not fd then
        return empty_state()
    end
    local raw = fd:read("*a")
    fd:close()

    local ok, data = pcall(vim.json.decode, raw)
    if not ok then
        return empty_state()
    end
    return normalize(data)
end

-- 保存データを書き込む
function M.save(data)
    local path = state_path()
    local dir = vim.fs.dirname(path)
    if dir and dir ~= "" then
        vim.fn.mkdir(dir, "p")
    end
    local fd = io.open(path, "wb")
    if not fd then
        return false
    end
    fd:write(vim.json.encode(normalize(data)))
    fd:close()
    return true
end

-- 最近開いたRFCの一覧を返す
function M.recent()
    return M.load().recent
end

-- ブックマークの一覧を返す
function M.bookmarks()
    return M.load().bookmarks
end

-- 読書位置の一覧を返す
function M.positions()
    return M.load().positions
end

-- 指定したRFCの読書位置を返す
function M.position(number)
    number = normalize_number(number)
    if not number then
        return nil
    end
    return M.load().positions[tostring(number)]
end

-- 読書位置を保存する
function M.set_position(number, value)
    number = normalize_number(number)
    local position = normalize_position(value)
    if not number or not position then
        return nil
    end
    position.ts = os.time()

    local data = M.load()
    data.positions[tostring(number)] = position
    M.save(data)
    return position
end

-- 最近開いたRFCの先頭へ追加する（重複は先頭へ移動）
function M.add_recent(number, title)
    number = normalize_number(number)
    if not number then
        return M.load()
    end

    local data = M.load()
    local recent = {}
    -- 同じRFCを除いてから先頭へ積み直す
    for _, entry in ipairs(data.recent) do
        if entry.number ~= number then
            recent[#recent + 1] = entry
        end
    end
    table.insert(recent, 1, {
        number = number,
        title = tostring(title or ""),
        ts = os.time(),
    })

    -- 履歴の上限を超えた分は古いものから落とす
    local limit = config.options.recent_limit or 10
    while #recent > limit do
        table.remove(recent)
    end

    data.recent = recent
    M.save(data)
    return data
end

-- ブックマークを追加・削除する。追加したら true、削除したら false を返す
function M.toggle_bookmark(number, title)
    if M.is_bookmarked(number) then
        return not M.remove_bookmark(number)
    end
    return M.add_bookmark(number, title)
end

-- ブックマークを追加する。すでにあれば false を返す
function M.add_bookmark(number, title)
    number = normalize_number(number)
    if not number or M.is_bookmarked(number) then
        return false
    end

    local data = M.load()
    table.insert(data.bookmarks, 1, {
        number = number,
        title = tostring(title or ""),
    })
    M.save(data)
    return true
end

-- ブックマークを削除する。なければ false を返す
function M.remove_bookmark(number)
    number = normalize_number(number)
    if not number then
        return false
    end

    local data = M.load()
    for index, entry in ipairs(data.bookmarks) do
        if entry.number == number then
            table.remove(data.bookmarks, index)
            M.save(data)
            return true
        end
    end
    return false
end

-- ブックマーク済みかどうかを返す
function M.is_bookmarked(number)
    number = normalize_number(number)
    if not number then
        return false
    end
    for _, entry in ipairs(M.load().bookmarks) do
        if entry.number == number then
            return true
        end
    end
    return false
end

return M
