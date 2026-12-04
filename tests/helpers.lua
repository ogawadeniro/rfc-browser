-- テスト用の小さなヘルパ
local M = {}

-- 値が一致することを確認する
function M.eq(actual, expected, message)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(
            message or "eq",
            vim.inspect(expected),
            vim.inspect(actual)
        ), 2)
    end
end

-- 真であることを確認する
function M.ok(value, message)
    if not value then
        error((message or "expected truthy value"), 2)
    end
end

-- 文字列を含むことを確認する
function M.contains(text, pattern, message)
    if not tostring(text):find(pattern, 1, true) then
        error(("%s: %q に %q が含まれません"):format(message or "contains", tostring(text), pattern), 2)
    end
end

-- フィクスチャを読む
function M.fixture(root, name)
    local path = root .. "/tests/fixtures/" .. name
    local fd = assert(io.open(path, "rb"))
    local data = fd:read("*a")
    fd:close()
    return data
end

-- テストファイルのプロジェクトルートを返す
function M.root()
    local source = debug.getinfo(1, "S").source:sub(2)
    return vim.fn.fnamemodify(source, ":p:h:h")
end

return M
