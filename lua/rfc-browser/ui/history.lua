-- RFCを跨いだジャンプ履歴（戻る・進む）を管理するモジュール
local M = {}

-- 履歴の最大件数
local LIMIT = 100

local back_stack = {}
local forward_stack = {}

local function push(stack, entry)
    stack[#stack + 1] = entry
    if #stack > LIMIT then
        table.remove(stack, 1)
    end
end

-- 現在位置を戻る履歴に積む。新しいジャンプで進む履歴はクリアする
-- entry: { number = 9110, line = 10, col = 0 }
function M.record(entry)
    if not entry then
        return
    end
    local last = back_stack[#back_stack]
    -- 同じ位置の連続記録は避ける
    if last and last.number == entry.number and last.line == entry.line and last.col == entry.col then
        return
    end
    push(back_stack, entry)
    forward_stack = {}
end

-- 1つ前の位置を返す。現在位置は進む履歴へ積む
function M.back(current)
    if #back_stack == 0 then
        return nil
    end
    local entry = table.remove(back_stack)
    if current then
        push(forward_stack, current)
    end
    return entry
end

-- 1つ先の位置を返す。現在位置は戻る履歴へ積む
function M.forward(current)
    if #forward_stack == 0 then
        return nil
    end
    local entry = table.remove(forward_stack)
    if current then
        push(back_stack, current)
    end
    return entry
end

-- テスト用に履歴を消す
function M._reset()
    back_stack = {}
    forward_stack = {}
end

-- テスト用に件数を返す
function M._sizes()
    return #back_stack, #forward_stack
end

return M
