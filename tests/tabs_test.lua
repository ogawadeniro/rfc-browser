-- タブ管理のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")

local state_file = vim.fn.tempname() .. "/state.json"
config.setup({ state_file = state_file, tab_limit = 2, cache_dir = vim.fn.tempname() })

local index = require("rfc-browser.core.index")
index._set({
    ["9001"] = { number = 9001, title = "One" },
    ["9002"] = { number = 9002, title = "Two" },
    ["9003"] = { number = 9003, title = "Three" },
})

local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local tabs = require("rfc-browser.ui.tabs")
local tabbar_namespace = vim.api.nvim_create_namespace("rfc-browser-tabbar")

local sample = ast.parse(parser.parse(t.fixture(root, "sample.xml")))
local function doc(number, title)
    return {
        number = number,
        format = "xml",
        meta = { title = title },
        ast = sample,
    }
end

local function entries()
    return (tabs.list())
end

local function find_number(number)
    local list = entries()
    for _, entry in ipairs(list) do
        if entry.number == number then
            return entry
        end
    end
    return nil
end

tabs._reset()
tabs.home_tab()
local list, active = tabs.list()
t.eq(#list, 1, "home tab")
t.eq(active.kind, "home", "home active")
t.eq(active.state.layout.tabbar.col, active.state.layout.prompt.col, "home tab left aligned")
t.eq(active.state.layout.tabbar.row + 1, active.state.layout.prompt.row, "home tab touches window")
t.eq(active.state.layout.tabbar.width, active.state.layout.footer.width, "home tab width")

-- RFCBrowser全体の外枠
local frame = tabs._frame()
t.ok(frame and frame.win and vim.api.nvim_win_is_valid(frame.win), "outer frame exists")
local frame_cfg = vim.api.nvim_win_get_config(frame.win)
t.eq(frame_cfg.relative, "editor", "outer frame is floating")
t.eq(frame_cfg.focusable, false, "outer frame is not focusable")
t.eq(frame_cfg.zindex, 10, "outer frame is the backmost layer")
t.eq(frame_cfg.width, vim.o.columns - 2, "outer frame width")
t.eq(frame_cfg.height, vim.o.lines - vim.o.cmdheight - 2, "outer frame height")
local bar = tabs._bar()
t.ok(bar and bar.win and vim.api.nvim_win_is_valid(bar.win), "tabbar exists")
t.eq(vim.api.nvim_win_get_config(bar.win).zindex, 30, "tabbar is in the chrome layer")

-- Homeタブは閉じられない
tabs.close_active()
list, active = tabs.list()
t.eq(#list, 1, "home is not closed")
t.eq(active.kind, "home", "home stays active")

tabs.open_doc(doc(9001, "One"))
list, active = tabs.list()
t.eq(#list, 2, "first rfc tab")
t.eq(active.number, 9001, "first rfc active")
t.ok(find_number(9001), "rfc1 exists")
t.eq(active.state.layout.tabbar.row + 1, active.state.layout.body.row, "tabbar touches rfc window")
t.eq(active.state.layout.tabbar.width, active.state.layout.footer.width, "rfc tab width")
t.eq(active.state.layout.tabbar.col, active.state.layout.toc.col, "rfc tab left aligned")

tabs.open_doc(doc(9002, "Two"))
list, active = tabs.list()
t.eq(#list, 3, "second rfc tab")
t.eq(active.number, 9002, "second rfc active")

-- 同じRFCは既存タブへ切り替わる
tabs.open_doc(doc(9001, "One"))
list, active = tabs.list()
t.eq(#list, 3, "duplicate does not increase")
t.eq(active.number, 9001, "duplicate switches to existing")

-- タブバーが表示され、アクティブタブがハイライトされる
local bar = tabs._bar()
t.ok(bar and bar.win and vim.api.nvim_win_is_valid(bar.win), "tabbar exists")
local bar_line = vim.api.nvim_buf_get_lines(bar.buf, 0, -1, false)[1]
t.contains(bar_line, "Home", "tabbar home")
t.contains(bar_line, "9001", "tabbar rfc1")
t.contains(bar_line, "9002", "tabbar rfc2")
t.ok(not bar_line:find("│", 1, true), "no text separator")
local active_marks = 0
local inactive_marks = 0
for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(bar.buf, tabbar_namespace, 0, -1, { details = true })) do
    if mark[4].hl_group == "RfcBrowserTabActive" then
        active_marks = active_marks + 1
    elseif mark[4].hl_group == "RfcBrowserTabInactive" then
        inactive_marks = inactive_marks + 1
    end
end
t.eq(active_marks, 1, "active tab highlight")
t.eq(inactive_marks, #list - 1, "inactive tab backgrounds")

-- 非アクティブは旧アクティブ色、アクティブは枠線色
local function resolve_hl(name)
    local hl = vim.api.nvim_get_hl(0, { name = name, link = true })
    if hl.link then
        return resolve_hl(hl.link)
    end
    return vim.api.nvim_get_hl(0, { name = name, link = false })
end
local active_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserTabActive", link = false })
local border_hl = resolve_hl("FloatBorder")
local normal_hl = resolve_hl("Normal")
t.eq(active_hl.bg, border_hl.fg or normal_hl.fg, "active tab uses border color")
local function luminance(color)
    if type(color) ~= "number" then
        return nil
    end
    local r = math.floor(color / 65536) % 256
    local g = math.floor(color / 256) % 256
    local b = color % 256
    return 0.299 * r + 0.587 * g + 0.114 * b
end
t.ok((luminance(active_hl.fg) or 255) < 100, "active tab text is dark")
t.eq(vim.api.nvim_get_hl(0, { name = "RfcBrowserTabInactive", link = true }).link, "PmenuSel", "inactive tab uses old active color")

-- gt/gT 相当の移動
tabs.next(1)
local _, next_active = tabs.list()
t.eq(next_active.number, 9002, "next tab")
tabs.next(-1)
local _, prev_active = tabs.list()
t.eq(prev_active.number, 9001, "prev tab")

-- タブ上限を超えたら古いタブを閉じる
tabs.open_doc(doc(9003, "Three"))
list, active = tabs.list()
t.eq(#list, 3, "limit keeps tab count")
t.eq(active.number, 9003, "new tab active")
t.eq(find_number(9002), nil, "oldest non-active tab closed")
t.ok(find_number(9001), "active tab remains")

-- 見た目上は閉じるが、タブ状態は保持する
tabs.close_all()
list, active = tabs.list()
t.eq(#list, 3, "close all keeps tab state")
t.eq(active, nil, "no active tab after close all")
t.eq(tabs._bar(), nil, "tabbar closed after close all")

-- もう一度開くと前の状態へ復帰する
tabs.home_tab()
list, active = tabs.list()
t.eq(#list, 3, "tabs restored")
t.eq(active.kind, "home", "home restored")
t.ok(tabs._bar(), "tabbar restored")
tabs.open_doc(doc(9003, "Three"))
list, active = tabs.list()
t.eq(#list, 3, "existing rfc restored without duplicate")
t.eq(active.number, 9003, "rfc active after restore")

-- 現在のタブを閉じると次のタブへ
tabs.close_active()
list, active = tabs.list()
t.eq(#list, 2, "close reduces tabs")
t.eq(active.number, 9001, "close activates neighbor")

-- Homeタブは閉じられない
tabs.close_active()
list, active = tabs.list()
t.eq(#list, 1, "home remains")
t.eq(active.kind, "home", "home active")
tabs.close_active()
list, active = tabs.list()
t.eq(#list, 1, "home cannot be closed")
t.eq(active.kind, "home", "home stays active")

tabs._reset()
t.eq(tabs._frame(), nil, "outer frame closed")

vim.fn.delete(vim.fs.dirname(state_file), "rf")
print("tabs_test: ok")
