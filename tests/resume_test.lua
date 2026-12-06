-- 読書位置の保存と復元のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.o.columns = 120
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

config.setup({
    state_file = vim.fn.tempname() .. "/state.json",
    cache_dir = vim.fn.tempname(),
})

local index = require("rfc-browser.core.index")
index._set({
    ["9999"] = { number = 9999, title = "Sample RFC" },
})

local store = require("rfc-browser.core.store")
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local viewer = require("rfc-browser.ui.viewer")

local f = assert(io.open(root .. "/tests/fixtures/sample.xml", "rb"))
local raw = f:read("*a")
f:close()

local doc = {
    number = 9999,
    format = "xml",
    meta = index.get(9999),
    ast = ast.parse(parser.parse(raw)),
}

local buf = viewer.show(doc)
local state = viewer.states[buf]
t.ok(state, "viewer state")

-- 2番目のセクションへ移動して位置を保存する
local section = state.result.sections[2]
t.ok(section, "second section exists")
vim.api.nvim_win_set_cursor(state.body_win, { section.line, 0 })
local position = viewer.position(buf)
t.eq(position.section_index, 2, "position section index")
t.eq(position.line, section.line, "position line")
t.ok(position.section_label and position.section_label ~= "", "position label")

store.set_position(9999, position)
t.eq(store.position(9999).section_index, 2, "position persisted")

-- 閉じて開き直し、保存位置へ復元する
viewer.close(buf)
local buf2 = viewer.show(doc)
local state2 = viewer.states[buf2]
t.ok(state2, "second viewer state")
local restored = viewer.restore_position(state2, store.position(9999))
t.ok(restored, "position restored")
t.eq(vim.api.nvim_win_get_cursor(state2.body_win)[1], section.line, "cursor restored to section")

-- セクションが無い場合は行番号へフォールバックする
local fallback = viewer.restore_position(state2, { section_index = 999, line = 3 })
t.ok(fallback, "fallback restored")
t.eq(vim.api.nvim_win_get_cursor(state2.body_win)[1], 3, "fallback uses line")

viewer.close(buf2)

print("resume_test: ok")
