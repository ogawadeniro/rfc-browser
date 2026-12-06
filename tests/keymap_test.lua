-- q / C-c / x のキーマップテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

config.setup({ state_file = vim.fn.tempname() .. "/state.json", cache_dir = vim.fn.tempname() })

local index = require("rfc-browser.core.index")
index._set({
    ["9001"] = { number = 9001, title = "One" },
    ["9002"] = { number = 9002, title = "Two" },
    ["9003"] = { number = 9003, title = "Three" },
})

local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local tabs = require("rfc-browser.ui.tabs")
local sample = ast.parse(parser.parse(t.fixture(root, "sample.xml")))

local function doc(number, title)
    return {
        number = number,
        format = "xml",
        meta = { title = title },
        ast = sample,
    }
end

local function press(keys)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
end

tabs._reset()
tabs.home_tab()
tabs.open_doc(doc(9001, "One"))
tabs.open_doc(doc(9002, "Two"))

local list, active = tabs.list()
t.eq(#list, 3, "tabs opened")
t.eq(active.number, 9002, "rfc active")

-- M でメタデータパネルを開閉できる
local body_buf = tabs.active_entry().state.body_buf
press("M")
t.eq(vim.bo.filetype, "rfc-meta", "M opens metadata")
press("q")
t.eq(vim.api.nvim_get_current_buf(), body_buf, "q closes metadata")

-- x はRFCタブだけ閉じる
press("x")
list, active = tabs.list()
t.eq(#list, 2, "x closes current rfc tab")
t.eq(active.number, 9001, "x activates neighbor")

-- Homeではxは効かない
tabs.home_tab()
press("x")
list, active = tabs.list()
t.eq(#list, 2, "x does not close home")
t.eq(active.kind, "home", "home remains active")

-- q はどのタブでも全体を閉じる（タブ状態は保持）
tabs.open_doc(doc(9003, "Three"))
list, active = tabs.list()
t.eq(#list, 3, "third tab opened")
t.eq(active.number, 9003, "third tab active")
press("q")
list, active = tabs.list()
t.eq(#list, 3, "q keeps tab state")
t.eq(active, nil, "q closes all windows")
t.eq(tabs._bar(), nil, "q closes tabbar")
t.eq(tabs._frame(), nil, "q closes outer frame")

-- C-c も同様
tabs.home_tab()
press("<C-c>")
list, active = tabs.list()
t.eq(#list, 3, "C-c keeps tab state")
t.eq(active, nil, "C-c closes all windows")

-- g<Tab> / g<S-Tab> でタブを移動する
tabs._reset()
tabs.home_tab()
tabs.open_doc(doc(9001, "One"))
tabs.open_doc(doc(9002, "Two"))
tabs.home_tab()
press("g<Tab>")
list, active = tabs.list()
t.eq(active.number, 9001, "g<Tab> moves to the next tab")
press("g<S-Tab>")
list, active = tabs.list()
t.eq(active.kind, "home", "g<S-Tab> moves to the previous tab")

tabs._reset()
print("keymap_test: ok")
