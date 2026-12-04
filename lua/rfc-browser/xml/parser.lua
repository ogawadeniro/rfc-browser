-- 依存なしの軽量XMLパーサ
-- RFC本文XML（xml2rfc v3）で使われる範囲をカバーする
local M = {}

local ENTITIES = {
    amp = "&",
    lt = "<",
    gt = ">",
    quot = '"',
    apos = "'",
    nbsp = " ",
    ensp = " ",
    emsp = " ",
    thinsp = " ",
    ndash = "–",
    mdash = "—",
    hellip = "…",
    lsquo = "‘",
    rsquo = "’",
    ldquo = "“",
    rdquo = "”",
    copy = "©",
    reg = "®",
    trade = "™",
    times = "×",
    divide = "÷",
    plusmn = "±",
    deg = "°",
    micro = "µ",
    para = "¶",
    sect = "§",
    middot = "·",
    bull = "•",
    dagger = "†",
    Dagger = "‡",
    permil = "‰",
    prime = "′",
    Prime = "″",
    frasl = "⁄",
    euro = "€",
    pound = "£",
    yen = "¥",
    cent = "¢",
    larr = "←",
    rarr = "→",
    uarr = "↑",
    darr = "↓",
    harr = "↔",
    rArr = "⇒",
    lArr = "⇐",
    hArr = "⇔",
    infin = "∞",
    ne = "≠",
    le = "≤",
    ge = "≥",
    asymp = "≈",
    equiv = "≡",
    sum = "∑",
    prod = "∏",
    radic = "√",
    int = "∫",
    part = "∂",
    nabla = "∇",
    isin = "∈",
    notin = "∉",
    cap = "∩",
    cup = "∪",
    sube = "⊆",
    supe = "⊇",
    oplus = "⊕",
    otimes = "⊗",
    perp = "⊥",
    sdot = "⋅",
    lceil = "⌈",
    rceil = "⌉",
    lfloor = "⌊",
    rfloor = "⌋",
    loz = "◊",
    spades = "♠",
    clubs = "♣",
    hearts = "♥",
    diams = "♦",
}

-- 実体参照と数値文字参照をデコードする
local function decode_entities(text)
    if not text:find("&", 1, true) then
        return text
    end
    return (text:gsub("&(#?[%w]+);", function(entity)
        if entity:sub(1, 1) == "#" then
            local num = entity:sub(2)
            local code
            if num:sub(1, 1):lower() == "x" then
                code = tonumber(num:sub(2), 16)
            else
                code = tonumber(num)
            end
            if not code then
                return "&" .. entity .. ";"
            end
            local ok, ch = pcall(vim.fn.nr2char, code)
            return ok and ch or ("&" .. entity .. ";")
        end
        return ENTITIES[entity] or ("&" .. entity .. ";")
    end))
end

-- 属性文字列を解析する
local function parse_attrs(text)
    local attrs = {}
    local pos = 1
    while pos <= #text do
        local _, after_key, key = text:find("([%w_:%.%-]+)%s*=%s*", pos)
        if not key then
            break
        end
        local quote = text:sub(after_key + 1, after_key + 1)
        if quote ~= '"' and quote ~= "'" then
            break
        end
        local value_end = text:find(quote, after_key + 2, true)
        if not value_end then
            break
        end
        attrs[key] = decode_entities(text:sub(after_key + 2, value_end - 1))
        pos = value_end + 1
    end
    return attrs
end

-- XML文字列をツリーへ変換する
-- 返り値: { name = タグ名, attrs = {}, children = { 要素 | 文字列 } }
function M.parse(xml)
    if type(xml) ~= "string" then
        error("XML text is required")
    end

    local root
    local stack = {}
    local pos = 1
    local len = #xml

    -- BOM を読み飛ばす
    if xml:sub(1, 3) == "\239\187\191" then
        pos = 4
    end

    local function append(node)
        if #stack > 0 then
            local parent = stack[#stack]
            parent.children[#parent.children + 1] = node
        elseif root == nil then
            root = node
        end
    end

    while pos <= len do
        local lt = xml:find("<", pos, true)
        if not lt then
            -- 残りはテキスト
            if #stack > 0 then
                append(decode_entities(xml:sub(pos)))
            end
            break
        end

        -- タグの前のテキスト
        if lt > pos and #stack > 0 then
            append(decode_entities(xml:sub(pos, lt - 1)))
        end

        local marker = xml:sub(lt + 1, lt + 1)
        if marker == "!" then
            if xml:sub(lt, lt + 3) == "<!--" then
                -- コメント
                local close = xml:find("-->", lt + 4, true)
                pos = close and (close + 3) or (len + 1)
            elseif xml:sub(lt, lt + 8) == "<![CDATA[" then
                -- CDATA はデコードせずそのまま文字列として扱う
                local close = xml:find("]]>", lt + 9, true)
                local text = xml:sub(lt + 9, (close or (len + 1)) - 1)
                if #stack > 0 then
                    append(text)
                end
                pos = close and (close + 3) or (len + 1)
            else
                -- DOCTYPE などは最初の > まで読み飛ばす
                local close = xml:find(">", lt + 2, true)
                pos = close and (close + 1) or (len + 1)
            end
        elseif marker == "?" then
            -- XML宣言 / 処理命令
            local close = xml:find("?>", lt + 2, true)
            pos = close and (close + 2) or (len + 1)
        elseif marker == "/" then
            -- 閉じタグ
            local close = xml:find(">", lt + 2, true)
            if #stack > 0 then
                table.remove(stack)
            end
            pos = close and (close + 1) or (len + 1)
        else
            -- 開始タグ
            local close = xml:find(">", lt + 1, true)
            if not close then
                break
            end
            local inner = xml:sub(lt + 1, close - 1)
            local self_closing = inner:sub(-1) == "/"
            if self_closing then
                inner = inner:sub(1, -2)
            end
            local name, rest = inner:match("^([%w_:%.%-]+)(.*)$")
            if name then
                local element = {
                    name = name,
                    attrs = parse_attrs(rest or ""),
                    children = {},
                }
                append(element)
                if not self_closing then
                    stack[#stack + 1] = element
                end
            end
            pos = close + 1
        end
    end

    return root
end

-- 要素ノードかどうか
function M.is_element(node)
    return type(node) == "table" and node.name ~= nil
end

-- 最初に一致する子要素を返す
function M.child(node, name)
    if not node or not node.children then
        return nil
    end
    for _, child in ipairs(node.children) do
        if M.is_element(child) and child.name == name then
            return child
        end
    end
    return nil
end

-- 一致する子要素をすべて返す
function M.children(node, name)
    local out = {}
    if not node or not node.children then
        return out
    end
    for _, child in ipairs(node.children) do
        if M.is_element(child) and child.name == name then
            out[#out + 1] = child
        end
    end
    return out
end

-- 要素配下のテキストをすべて連結する
function M.text(node)
    if not node then
        return ""
    end
    if type(node) == "string" then
        return node
    end
    local parts = {}
    for _, child in ipairs(node.children or {}) do
        parts[#parts + 1] = M.text(child)
    end
    return table.concat(parts)
end

-- 空白を正規化したテキスト
function M.trimmed_text(node)
    local text = M.text(node)
    text = text:gsub("%s+", " ")
    text = text:gsub("^%s+", "")
    text = text:gsub("%s+$", "")
    return text
end

-- 指定タグの要素をストリーミング的に走査する（index.xml 用）
function M.each_element(xml, name, callback)
    local open = "<" .. name
    local close = "</" .. name .. ">"
    local pos = 1
    while true do
        local start_at = xml:find(open, pos, true)
        if not start_at then
            return
        end
        local next_char = xml:sub(start_at + #open, start_at + #open)
        if next_char == ">" or next_char == "/" or next_char:match("%s") then
            local end_at = xml:find(close, start_at, true)
            if not end_at then
                return
            end
            callback(xml:sub(start_at, end_at + #close - 1))
            pos = end_at + #close
        else
            -- "rfc-entry" と "rfc-entry-xxx" の取り違えを避ける
            pos = start_at + #open
        end
    end
end

return M
