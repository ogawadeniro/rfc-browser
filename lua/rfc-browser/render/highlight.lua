-- RFC本文中の意味のある文字列へハイライトを付ける
local M = {}

-- BCP 14（RFC 2119 / RFC 8174）の要求キーワード
-- 長いフレーズから先に判定して、部分一致を避ける
local REQUIREMENTS = {
    { phrase = "MUST NOT", hl = "RfcBrowserRequirementMust" },
    { phrase = "SHALL NOT", hl = "RfcBrowserRequirementMust" },
    { phrase = "NOT RECOMMENDED", hl = "RfcBrowserRequirementShould" },
    { phrase = "SHOULD NOT", hl = "RfcBrowserRequirementShould" },
    { phrase = "MUST", hl = "RfcBrowserRequirementMust" },
    { phrase = "REQUIRED", hl = "RfcBrowserRequirementMust" },
    { phrase = "SHALL", hl = "RfcBrowserRequirementMust" },
    { phrase = "SHOULD", hl = "RfcBrowserRequirementShould" },
    { phrase = "RECOMMENDED", hl = "RfcBrowserRequirementShould" },
    { phrase = "MAY", hl = "RfcBrowserRequirementMay" },
    { phrase = "OPTIONAL", hl = "RfcBrowserRequirementMay" },
}

-- 参照っぽい文字列
local REFERENCES = {
    { pattern = "%[RFC%d+%]", hl = "RfcBrowserReference" },
    { pattern = "%[BCP%d+%]", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]RFC %d+%f[%W]", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]BCP %d+%f[%W]", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]Section %d+[%d%.]*%f[%W]", hl = "RfcBrowserReference" },
    { pattern = "§%s*%d+[%d%.]*", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]Appendix%s+[A-Z]%f[%W]", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]Table%s+%d+%f[%W]", hl = "RfcBrowserReference" },
    { pattern = "%f[%w]Figure%s+%d+%f[%W]", hl = "RfcBrowserReference" },
}

-- コード・artwork 行を除外する
local function code_lines(result)
    local skip = {}
    for _, mark in ipairs(result.marks or {}) do
        if mark.hl == "RfcBrowserCode" then
            skip[mark.line] = true
        end
    end
    return skip
end

-- 大文字キーワードを探す
local function add_requirement(matches, line, text)
    for _, item in ipairs(REQUIREMENTS) do
        local pattern = "%f[%u]" .. item.phrase .. "%f[%U]"
        local init = 1
        while true do
            local start_col, end_col = text:find(pattern, init)
            if not start_col then
                break
            end
            matches[#matches + 1] = {
                line = line,
                start_col = start_col,
                end_col = end_col,
                hl = item.hl,
            }
            init = end_col + 1
        end
    end
end

-- 参照っぽい文字列を探す
local function add_reference(matches, line, text)
    for _, item in ipairs(REFERENCES) do
        local init = 1
        while true do
            local start_col, end_col = text:find(item.pattern, init)
            if not start_col then
                break
            end
            matches[#matches + 1] = {
                line = line,
                start_col = start_col,
                end_col = end_col,
                hl = item.hl,
            }
            init = end_col + 1
        end
    end
end

-- 重なったマッチを除く（先に始まるもの、同じ開始位置なら長いもの優先）
local function apply_matches(buf, ns, matches)
    table.sort(matches, function(a, b)
        if a.line ~= b.line then
            return a.line < b.line
        end
        if a.start_col ~= b.start_col then
            return a.start_col < b.start_col
        end
        return a.end_col > b.end_col
    end)

    local last_line, last_end = nil, 0
    for _, match in ipairs(matches) do
        if match.line ~= last_line then
            last_line = match.line
            last_end = 0
        end
        if match.start_col > last_end then
            pcall(vim.api.nvim_buf_set_extmark, buf, ns, match.line - 1, match.start_col - 1, {
                end_col = match.end_col,
                hl_group = match.hl,
                priority = 110,
            })
            last_end = match.end_col
        end
    end
end

-- バッファへ意味のある文字列のハイライトを適用する
function M.apply(buf, result, ns)
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return
    end
    ns = ns or vim.api.nvim_create_namespace("rfc-browser-highlight")

    local skip = code_lines(result)
    local matches = {}
    for line, text in ipairs(result.lines or {}) do
        if text ~= "" and not skip[line] then
            add_requirement(matches, line, text)
            add_reference(matches, line, text)
        end
    end
    apply_matches(buf, ns, matches)
end

return M
