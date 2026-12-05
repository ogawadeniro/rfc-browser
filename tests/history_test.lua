-- ジャンプ履歴のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local history = require("rfc-browser.ui.history")

history._reset()
local back, forward = history._sizes()
t.eq(back, 0, "initial back stack is empty")
t.eq(forward, 0, "initial forward stack is empty")

-- 位置を記録できる
history.record({ number = 9110, line = 10, col = 0 })
history.record({ number = 9110, line = 20, col = 0 })
back, forward = history._sizes()
t.eq(back, 2, "records positions")
t.eq(forward, 0, "record clears forward")

-- 同じ位置の連続記録はスキップする
history.record({ number = 9110, line = 20, col = 0 })
back, forward = history._sizes()
t.eq(back, 2, "duplicate position is skipped")

-- 戻る
local entry = history.back({ number = 9110, line = 30, col = 0 })
t.eq(entry.line, 20, "back returns the previous position")
back, forward = history._sizes()
t.eq(back, 1, "back pops the back stack")
t.eq(forward, 1, "back pushes the current position to forward")

-- 進む
local next_entry = history.forward({ number = 9110, line = 20, col = 0 })
t.eq(next_entry.line, 30, "forward returns the next position")
back, forward = history._sizes()
t.eq(back, 2, "forward pushes the current position to back")
t.eq(forward, 0, "forward pops the forward stack")

-- 新しい記録で進む履歴が消える
local previous = history.back({ number = 9110, line = 25, col = 0 })
t.eq(previous.line, 20, "back again")
history.record({ number = 9111, line = 5, col = 0 })
back, forward = history._sizes()
t.eq(forward, 0, "new record clears forward")

-- 空の履歴では nil を返す
history._reset()
t.eq(history.back({ number = 9110, line = 1, col = 0 }), nil, "back on empty returns nil")
t.eq(history.forward({ number = 9110, line = 1, col = 0 }), nil, "forward on empty returns nil")

print("history_test: ok")
