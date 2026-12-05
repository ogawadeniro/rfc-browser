-- fzy 方式の曖昧検索スコアラー
-- 連続一致・単語の先頭・パス区切り直後の一致を優遇する
-- John Hawthorn の fzy (MIT) のアルゴリズムを Lua に移植している
local M = {}

-- fzy と同じスコア定数
local SCORE_GAP_LEADING = -0.005
local SCORE_GAP_TRAILING = -0.005
local SCORE_GAP_INNER = -0.01
local SCORE_MATCH_CONSECUTIVE = 1.0
local SCORE_MATCH_SLASH = 0.9
local SCORE_MATCH_WORD = 0.8
local SCORE_MATCH_CAPITAL = 0.7
local SCORE_MATCH_DOT = 0.6
local SCORE_MAX = math.huge
local SCORE_MIN = -math.huge
local MATCH_MAX_LENGTH = 1024

local function is_lower(c)
    return c:match("%l") ~= nil
end

local function is_upper(c)
    return c:match("%u") ~= nil
end

-- 各位置でマッチしたときのボーナスを前計算する
local function precompute_bonus(haystack)
    local bonus = {}
    -- 先頭は区切りの直後として扱う
    local prev = "/"
    for i = 1, #haystack do
        local c = haystack:sub(i, i)
        if prev == "/" then
            bonus[i] = SCORE_MATCH_SLASH
        elseif prev == "-" or prev == "_" or prev == " " then
            bonus[i] = SCORE_MATCH_WORD
        elseif prev == "." then
            bonus[i] = SCORE_MATCH_DOT
        elseif is_lower(prev) and is_upper(c) then
            bonus[i] = SCORE_MATCH_CAPITAL
        else
            bonus[i] = 0
        end
        prev = c
    end
    return bonus
end

-- needle が haystack に部分列として現れるか
function M.has_match(needle, haystack)
    local ln = needle:lower()
    local lh = haystack:lower()
    local j = 1
    for i = 1, #ln do
        j = lh:find(ln:sub(i, i), j, true)
        if not j then
            return false
        end
        j = j + 1
    end
    return true
end

-- タイトルごとの前計算をキャッシュする
-- 同じタイトルに何度も検索するので、lower や文字配列の生成を繰り返さない
local prepare_cache = {}
local prepare_cache_size = 0
local PREPARE_CACHE_LIMIT = 20000

local function prepare(haystack)
    local cached = prepare_cache[haystack]
    if cached then
        return cached
    end

    local lower = haystack:lower()
    local chars = {}
    for j = 1, #lower do
        chars[j] = lower:sub(j, j)
    end
    cached = {
        chars = chars,
        bonus = precompute_bonus(haystack),
    }

    if prepare_cache_size >= PREPARE_CACHE_LIMIT then
        prepare_cache = {}
        prepare_cache_size = 0
    end
    prepare_cache[haystack] = cached
    prepare_cache_size = prepare_cache_size + 1
    return cached
end

-- 動的計画法で最良のマッチ位置のスコアを求める
-- 前の行と現在の行だけ保持すれば足りるので、メモリと確保コストを抑える
local function compute(needle, haystack)
    local n = #needle
    local m = #haystack
    local prepared = prepare(haystack)
    local chars = prepared.chars
    local bonus = prepared.bonus
    local ln = needle:lower()

    local prevD, prevM = {}, {}
    local curD, curM = {}, {}

    for i = 1, n do
        local prev = SCORE_MIN
        local gap = (i == n) and SCORE_GAP_TRAILING or SCORE_GAP_INNER
        local nc = ln:sub(i, i)
        for j = 1, m do
            if nc == chars[j] then
                local score
                if i == 1 then
                    score = (j - 1) * SCORE_GAP_LEADING + bonus[j]
                elseif j > 1 then
                    local a = prevM[j - 1] + bonus[j]
                    local b = prevD[j - 1] + SCORE_MATCH_CONSECUTIVE
                    score = (a > b) and a or b
                else
                    score = SCORE_MIN
                end
                curD[j] = score
                local gapped = prev + gap
                prev = (score > gapped) and score or gapped
                curM[j] = prev
            else
                curD[j] = SCORE_MIN
                prev = prev + gap
                curM[j] = prev
            end
        end
        prevD, curD = curD, prevD
        prevM, curM = curM, prevM
    end
    return prevM[m]
end

-- 1文字クエリは最良の一致位置を直接探す
local function compute_single(needle, haystack)
    local m = #haystack
    local lh = haystack:lower()
    local target = needle:lower()
    local best = SCORE_MIN
    -- 先頭は区切りの直後として扱う
    local prev = "/"
    for j = 1, m do
        local c = lh:sub(j, j)
        if c == target then
            local bonus
            if prev == "/" then
                bonus = SCORE_MATCH_SLASH
            elseif prev == "-" or prev == "_" or prev == " " then
                bonus = SCORE_MATCH_WORD
            elseif prev == "." then
                bonus = SCORE_MATCH_DOT
            elseif is_lower(prev) and is_upper(c) then
                bonus = SCORE_MATCH_CAPITAL
            else
                bonus = 0
            end
            local score = (j - 1) * SCORE_GAP_LEADING + bonus + (m - j) * SCORE_GAP_TRAILING
            if score > best then
                best = score
            end
        end
        prev = c
    end
    return best
end

-- needle が haystack にマッチしたときのスコアを返す（不一致なら nil）
function M.score(needle, haystack)
    local n = #needle
    local m = #haystack
    if n == 0 or m == 0 or n > m or m > MATCH_MAX_LENGTH then
        return nil
    end
    if n == m then
        return (needle:lower() == haystack:lower()) and SCORE_MAX or nil
    end
    if not M.has_match(needle, haystack) then
        return nil
    end
    if n == 1 then
        return compute_single(needle, haystack)
    end
    return compute(needle, haystack)
end

-- pos 以降で rest が部分列として現れるか
local function has_rest(lower, rest, pos)
    local j = pos
    for i = 1, #rest do
        j = lower:find(rest:sub(i, i), j, true)
        if not j then
            return false
        end
        j = j + 1
    end
    return true
end

-- マッチした文字の位置を返す（1始まりのバイト位置）
-- 単語の先頭を優先しつつ、後続が一致できなくなる場合は最初の出現に戻す
function M.match_positions(needle, haystack)
    local ln = needle:lower()
    local lh = haystack:lower()
    local n = #ln
    local m = #lh
    if n == 0 or m == 0 or n > m then
        return {}
    end

    local positions = {}
    local pos = 1
    for i = 1, n do
        local char = ln:sub(i, i)
        local earliest = lh:find(char, pos, true)
        if not earliest then
            return {}
        end

        local hit = earliest
        -- 単語の先頭にある同じ文字を優先する
        local j = pos
        while j <= m do
            j = lh:find(char, j, true)
            if not j then
                break
            end
            local prev_char = (j > 1) and lh:sub(j - 1, j - 1) or "/"
            if prev_char == "/" or prev_char == " " or prev_char == "-"
                or prev_char == "_" or prev_char == "." then
                -- 残りの文字がその先で一致できる場合だけ採用する
                if has_rest(lh, ln:sub(i + 1), j + 1) then
                    hit = j
                end
                break
            end
            j = j + 1
        end

        positions[#positions + 1] = hit
        pos = hit + 1
    end
    return positions
end

-- 複数トークンのマッチ位置をまとめて返す（重複は除外）
function M.query_match_positions(query, text)
    if not text or text == "" then
        return {}
    end
    local set = {}
    local found = false
    for token in query:lower():gmatch("%S+") do
        local positions = M.match_positions(token, text)
        if #positions == 0 then
            return {}
        end
        for _, p in ipairs(positions) do
            set[p] = true
            found = true
        end
    end
    if not found then
        return {}
    end
    local out = {}
    for p in pairs(set) do
        out[#out + 1] = p
    end
    table.sort(out)
    return out
end

-- 空白区切りの各トークンをあいまい一致させ、合計スコアを返す
-- 1つでも一致しなければ nil（AND検索）
function M.match_query(query, text)
    if not text or text == "" then
        return nil
    end
    local total = 0
    local tokens = 0
    for token in query:lower():gmatch("%S+") do
        tokens = tokens + 1
        local score = M.score(token, text)
        if not score then
            return nil
        end
        total = total + score
    end
    if tokens == 0 then
        return nil
    end
    return total
end

-- 貪欲マッチで近似スコアを計算する
-- prefer_word_start が true なら単語の先頭にある文字を優先する
local function greedy_score(needle, haystack, prefer_word_start)
    local n = #needle
    local m = #haystack
    local lower = haystack:lower()
    local ln = needle:lower()
    local pos = 1
    local prev = nil
    local score = 0
    for i = 1, n do
        local char = ln:sub(i, i)
        local hit = nil
        if prefer_word_start then
            -- 単語の先頭にある同じ文字を優先して探す
            local j = pos
            while j <= m do
                j = lower:find(char, j, true)
                if not j then
                    break
                end
                local prev_char = (j > 1) and lower:sub(j - 1, j - 1) or "/"
                if prev_char == "/" or prev_char == " " or prev_char == "-"
                    or prev_char == "_" or prev_char == "." then
                    hit = j
                    break
                end
                j = j + 1
            end
        end
        if not hit then
            hit = lower:find(char, pos, true)
        end
        if not hit then
            return nil
        end

        local prev_char = (hit > 1) and lower:sub(hit - 1, hit - 1) or "/"
        if prev ~= nil and hit == prev + 1 then
            score = score + SCORE_MATCH_CONSECUTIVE
        end
        if prev_char == "/" then
            score = score + SCORE_MATCH_SLASH
        elseif prev_char == " " or prev_char == "-" or prev_char == "_" then
            score = score + SCORE_MATCH_WORD
        elseif prev_char == "." then
            score = score + SCORE_MATCH_DOT
        elseif is_lower(prev_char) and is_upper(haystack:sub(hit, hit)) then
            score = score + SCORE_MATCH_CAPITAL
        end
        if prev ~= nil then
            score = score + (hit - prev - 1) * SCORE_GAP_INNER
        else
            score = score + (hit - 1) * SCORE_GAP_LEADING
        end
        prev = hit
        pos = hit + 1
    end
    score = score + (m - prev) * SCORE_GAP_TRAILING
    return score
end

-- 貪欲マッチによる近似スコア
-- 通常の貪欲マッチと単語先頭優先の貪欲マッチの高い方を使う
-- 候補を粗く絞り込むために使い、最終順位は match_query の精密スコアで決める
function M.coarse_score(needle, haystack)
    local n = #needle
    local m = #haystack
    if n == 0 or m == 0 or n > m then
        return nil
    end
    local plain = greedy_score(needle, haystack, false)
    local word = greedy_score(needle, haystack, true)
    if plain and word then
        return (plain > word) and plain or word
    end
    return plain or word
end

-- coarse_score を複数トークンに適用する
function M.coarse_match_query(query, text)
    if not text or text == "" then
        return nil
    end
    local total = 0
    local tokens = 0
    for token in query:lower():gmatch("%S+") do
        tokens = tokens + 1
        local score = M.coarse_score(token, text)
        if not score then
            return nil
        end
        total = total + score
    end
    if tokens == 0 then
        return nil
    end
    return total
end

-- テスト用にスコア定数を公開する
M.SCORE_MAX = SCORE_MAX

return M
