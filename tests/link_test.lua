-- RFC参照リンクを開くテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local viewer = require("rfc-browser.ui.viewer")
local actions = require("rfc-browser.ui.actions")
local link_ui = require("rfc-browser.core.link")
local history = require("rfc-browser.ui.history")

-- RFC番号の抽出とリンク先の解決
t.eq(link_ui.rfc_number("RFC2119"), 2119, "rfc_number parses RFC")
t.eq(link_ui.rfc_number("https://www.rfc-editor.org/rfc/rfc9110.html"), 9110, "rfc_number parses URL")
t.eq(link_ui.rfc_number("Section 5"), nil, "rfc_number ignores sections")
local empty = { section_by_anchor = {}, reference_lines = {} }
t.ok(link_ui.is_followable(empty, "RFC2119"), "RFC link is followable")
t.ok(not link_ui.is_followable(empty, "does-not-exist"), "unknown target is not followable")
t.ok(link_ui.is_followable({ section_by_anchor = { s = {} }, reference_lines = {} }, "s"), "section is followable")
t.ok(link_ui.is_followable({ section_by_anchor = {}, reference_lines = { BCP14 = 1 } }, "BCP14"), "reference is followable")
t.ok(link_ui.is_followable(empty, "https://example.com"), "external URL is followable")
t.ok(link_ui.is_external("RFC2119"), "RFC link is external")
t.ok(link_ui.is_external("https://example.com"), "URL is external")
t.ok(link_ui.is_external("mailto:a@example.com"), "mail is external")
t.ok(not link_ui.is_external("section-2"), "section is internal")
t.ok(not link_ui.is_external("BCP14"), "reference label is internal")

-- rfc-browser.open と vim.ui.open を差し替えて呼び出しを記録する
local open_calls = {}
local open_opts = {}
local real_plugin = package.loaded["rfc-browser"]
package.loaded["rfc-browser"] = {
    open = function(input, opts)
        open_calls[#open_calls + 1] = input
        open_opts[#open_opts + 1] = opts
    end,
}

local real_ui_open = vim.ui.open
local ui_opens = {}
vim.ui.open = function(url)
    ui_opens[#ui_opens + 1] = url
end

-- 通知も記録して、リンクで飛んだときに出ることを確認する
local real_notify = vim.notify
local notices = {}
vim.notify = function(msg, level)
    notices[#notices + 1] = { msg = msg, level = level }
end

local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "See RFC 2119 and https://example.com" })
local state = {
    result = {
        sections = {},
        section_by_anchor = {},
        reference_lines = {},
        links = {},
    },
}
viewer.states[buf] = state

-- RFC参照は新しいタブで開く
actions.jump(buf, "RFC2119")
t.eq(#open_calls, 1, "RFC link calls open once")
t.eq(open_calls[1], 2119, "RFC link opens RFC2119")
t.eq(#ui_opens, 0, "RFC link does not open a browser")

-- スペース入り・小文字も受け付ける
actions.jump(buf, "RFC 2324")
t.eq(open_calls[2], 2324, "RFC link with space opens the RFC")
actions.jump(buf, "rfc9000")
t.eq(open_calls[3], 9000, "lowercase RFC link opens the RFC")

-- rfc-editor の URL はプラグイン内で開く
actions.jump(buf, "https://www.rfc-editor.org/rfc/rfc9110.html")
t.eq(open_calls[4], 9110, "rfc-editor URL opens the RFC")

-- セクションリンクは新しいRFCを開かない
state.result.section_by_anchor["section-2"] = { line = 1 }
actions.jump(buf, "section-2")
t.eq(#open_calls, 4, "section link does not open a new RFC")

-- 一般の外部URLはブラウザで開く
actions.jump(buf, "https://example.com/page")
t.eq(#ui_opens, 1, "external URL opens in the browser")
t.eq(ui_opens[1], "https://example.com/page", "external URL is passed to ui.open")

-- follow もリンク下でRFCを開く
vim.cmd("split")
local win = vim.api.nvim_get_current_win()
vim.api.nvim_win_set_buf(win, buf)
vim.api.nvim_win_set_cursor(win, { 1, 4 })
state.result.links = {
    { line = 1, col = 4, end_col = 12, user_data = { target = "RFC2119", external = false } },
}
actions.follow(buf)
t.eq(#open_calls, 5, "follow opens the RFC link")
t.eq(open_calls[5], 2119, "follow opens RFC2119")

-- リンクで飛んだときに通知が出る
notices = {}
actions.jump(buf, "RFC2324")
t.eq(notices[#notices].msg, "[rfc-browser] Opening RFC2324", "RFC link notifies")

notices = {}
state.result.section_by_anchor["section-2"] = { line = 1, number = "2", title = "Test" }
actions.jump(buf, "section-2")
t.eq(notices[#notices].msg, "[rfc-browser] Jumped to Section 2", "section link notifies")

notices = {}
state.result.reference_lines["BCP14"] = 1
actions.jump(buf, "BCP14")
t.eq(notices[#notices].msg, "[rfc-browser] Jumped to [BCP14]", "reference link notifies")

notices = {}
actions.jump(buf, "https://example.com/notice")
t.eq(notices[#notices].msg, "[rfc-browser] Opened in the browser", "external link notifies")

-- ジャンプ履歴を戻る・進む
history._reset()
history.record({ number = 9110, line = 10, col = 0 })
history.record({ number = 9110, line = 20, col = 0 })
actions.back()
t.eq(open_calls[#open_calls], 9110, "back opens the previous RFC")
t.eq(open_opts[#open_opts].line, 20, "back restores the line")

history._reset()
history.record({ number = 9110, line = 10, col = 0 })
history.back({ number = 9110, line = 20, col = 0 })
actions.forward()
t.eq(open_calls[#open_calls], 9110, "forward opens the next RFC")
t.eq(open_opts[#open_opts].line, 20, "forward restores the line")

-- 後片付け
history._reset()
viewer.states[buf] = nil
vim.cmd("only")
vim.api.nvim_buf_delete(buf, { force = true })
vim.ui.open = real_ui_open
vim.notify = real_notify
package.loaded["rfc-browser"] = real_plugin

print("link_test: ok")
