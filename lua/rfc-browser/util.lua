-- 小さな共通ヘルパ
local M = {}

-- "RFC9110" / "rfc 9110" / 9110 のような入力を数値に正規化する
function M.normalize_number(input)
    if type(input) == "number" then
        if input > 0 and input == math.floor(input) then
            return input
        end
        return nil
    end
    if type(input) ~= "string" then
        return nil
    end
    local s = input:upper():gsub("%s+", "")
    s = s:gsub("^RFC", "")
    local n = tonumber(s)
    if not n or n <= 0 then
        return nil
    end
    return math.floor(n)
end

-- 表示幅（全角を2として数える）
function M.display_width(s)
    return vim.fn.strdisplaywidth(s)
end

-- プラグイン名付きの通知
function M.notify(msg, level)
    vim.notify("[rfc-browser] " .. tostring(msg), level or vim.log.levels.INFO)
end

-- 文字列を表示幅で分割する（幅を超える長い単語用）
function M.split_by_width(text, width)
    local chunks = {}
    local cur = {}
    local w = 0
    local count = vim.fn.strchars(text)
    for i = 0, count - 1 do
        local ch = vim.fn.strcharpart(text, i, 1)
        local cw = M.display_width(ch)
        if w + cw > width and #cur > 0 then
            chunks[#chunks + 1] = table.concat(cur)
            cur = {}
            w = 0
        end
        cur[#cur + 1] = ch
        w = w + cw
    end
    if #cur > 0 then
        chunks[#chunks + 1] = table.concat(cur)
    end
    return chunks
end

-- 文字列を行に分割する（改行コードを吸収）
function M.split_lines(text)
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = (line:gsub("\r$", ""))
    end
    return lines
end

return M
