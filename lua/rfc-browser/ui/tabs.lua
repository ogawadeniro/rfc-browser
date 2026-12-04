-- RFCBrowserのタブを管理するモジュール
local config = require("rfc-browser.config")
local util = require("rfc-browser.util")
local viewer = require("rfc-browser.ui.viewer")
local home = require("rfc-browser.ui.home")
local tabbar = require("rfc-browser.ui.tabbar")
local frame_ui = require("rfc-browser.ui.frame")

local M = {}

-- タブ一覧とアクティブタブ
local entries = {}
local active = nil
local bar = nil
local frame = nil
local next_id = 1
local use_counter = 0
local origin_win = nil

-- タブの表示名
local function tab_label(entry)
    if entry.kind == "home" then
        return "Home"
    end
    return tostring(entry.number)
end

-- ホームタブを探す
local function find_home()
    for _, entry in ipairs(entries) do
        if entry.kind == "home" then
            return entry
        end
    end
    return nil
end

-- RFCタブを探す
local function find_rfc(number)
    for _, entry in ipairs(entries) do
        if entry.kind == "rfc" and entry.number == number then
            return entry
        end
    end
    return nil
end

-- アクティブタブがあるか
function M.has_active()
    return active ~= nil
end

-- 現在のタブ一覧を返す（テスト用）
function M.list()
    return entries, active
end

-- 現在アクティブなタブを返す
function M.active_entry()
    return active
end

-- タブバーを更新する
function M.update_bar()
    if not active then
        tabbar.close(bar)
        bar = nil
        frame_ui.close(frame)
        frame = nil
        return
    end

    local frame_layout = frame_ui.layout()
    if not frame or not frame.win or not vim.api.nvim_win_is_valid(frame.win) then
        frame = frame_ui.open()
        frame_ui.resize(frame, frame_layout)
    else
        frame_ui.resize(frame, frame_layout)
    end

    local layout = active.state.layout
    local cfg = layout and layout.tabbar
    if not cfg then
        return
    end

    if not bar or not bar.win or not vim.api.nvim_win_is_valid(bar.win) then
        bar = tabbar.open({
            row = cfg.row,
            col = cfg.col,
            width = cfg.width,
        })
    else
        tabbar.resize(bar, {
            row = cfg.row,
            col = cfg.col,
            width = cfg.width,
        })
    end

    local items = {}
    for _, entry in ipairs(entries) do
        items[#items + 1] = {
            label = tab_label(entry),
            active = entry == active,
        }
    end
    tabbar.render(bar, items, cfg.width)
end

-- タブを非アクティブにする
local function deactivate(entry)
    if not entry then
        return
    end
    if entry.kind == "rfc" then
        viewer.deactivate(entry.state)
    else
        home.deactivate(entry.state)
    end
end

-- タブをアクティブにする
local function activate(entry)
    if not entry then
        return
    end
    if active == entry then
        M.update_bar()
        return
    end

    deactivate(active)
    active = entry
    use_counter = use_counter + 1
    entry.last_used = use_counter

    if entry.kind == "rfc" then
        viewer.activate(entry.state)
    else
        home.activate(entry.state)
    end
    M.update_bar()
end

-- タブの状態を破棄する
local function destroy(entry)
    local current = vim.api.nvim_get_current_win()
    if entry.kind == "rfc" then
        viewer.close(entry.state.body_buf)
    else
        home.close(entry.state.buf)
    end
    if vim.api.nvim_win_is_valid(current) then
        pcall(vim.api.nvim_set_current_win, current)
    end
end

-- タブを一覧から外す
local function remove(entry)
    for index, item in ipairs(entries) do
        if item == entry then
            table.remove(entries, index)
            return index
        end
    end
    return nil
end

-- ホームタブを開く
function M.home_tab()
    local entry = find_home()
    if not entry then
        if not origin_win then
            origin_win = vim.api.nvim_get_current_win()
        end
        local state = home.create()
        entry = {
            id = next_id,
            kind = "home",
            state = state,
            last_used = 0,
        }
        next_id = next_id + 1
        table.insert(entries, 1, entry)
    end
    activate(entry)
    return entry
end

-- RFCタブを開く（同じRFCが開いていれば切り替える）
function M.open_doc(doc, opts)
    local existing = find_rfc(doc.number)
    if existing then
        activate(existing)
        return existing
    end

    local limit = tonumber(config.options.tab_limit) or 10
    local rfc_entries = {}
    for _, entry in ipairs(entries) do
        if entry.kind == "rfc" then
            rfc_entries[#rfc_entries + 1] = entry
        end
    end

    if limit > 0 and #rfc_entries >= limit then
        local oldest = nil
        for _, entry in ipairs(rfc_entries) do
            if entry ~= active and (not oldest or entry.last_used < oldest.last_used) then
                oldest = entry
            end
        end
        if not oldest then
            util.notify("Tab limit reached", vim.log.levels.WARN)
            return nil
        end
        remove(oldest)
        destroy(oldest)
        util.notify(("Closed RFC%d because the tab limit was reached"):format(oldest.number), vim.log.levels.INFO)
    end

    if not origin_win then
        origin_win = vim.api.nvim_get_current_win()
    end

    local state = viewer.create(doc, opts)
    use_counter = use_counter + 1
    local entry = {
        id = next_id,
        kind = "rfc",
        number = doc.number,
        state = state,
        last_used = use_counter,
    }
    next_id = next_id + 1
    entries[#entries + 1] = entry
    activate(entry)
    return entry
end

-- 次のタブ / 前のタブへ移動する
function M.next(direction)
    if #entries < 2 then
        return
    end

    local index = 1
    for i, entry in ipairs(entries) do
        if entry == active then
            index = i
            break
        end
    end
    local next_index = ((index - 1 + direction) % #entries) + 1
    activate(entries[next_index])
end

-- 現在のタブを閉じる
function M.close_active()
    if not active then
        return
    end
    if active.kind == "home" then
        util.notify("The Home tab cannot be closed", vim.log.levels.INFO)
        return
    end

    local entry = active
    local index = remove(entry) or 1
    active = nil
    destroy(entry)

    if #entries == 0 then
        tabbar.close(bar)
        bar = nil
        if origin_win and vim.api.nvim_win_is_valid(origin_win) then
            pcall(vim.api.nvim_set_current_win, origin_win)
        end
        origin_win = nil
        return
    end

    if index > #entries then
        index = #entries
    end
    activate(entries[index])
end

-- すべてのウィンドウを閉じる（タブ状態は保持して次回復帰できるようにする）
function M.close_all()
    for _, entry in ipairs(entries) do
        deactivate(entry)
    end
    active = nil
    tabbar.close(bar)
    bar = nil
    frame_ui.close(frame)
    frame = nil
    if origin_win and vim.api.nvim_win_is_valid(origin_win) then
        pcall(vim.api.nvim_set_current_win, origin_win)
    end
end

-- テスト用にタブ状態をリセットする
function M._reset()
    while #entries > 0 do
        local entry = table.remove(entries)
        if entry then
            destroy(entry)
        end
    end
    active = nil
    tabbar.close(bar)
    bar = nil
    frame_ui.close(frame)
    frame = nil
    origin_win = nil
    next_id = 1
    use_counter = 0
end

-- テスト用にタブバーを返す
function M._bar()
    return bar
end

-- テスト用に外枠を返す
function M._frame()
    return frame
end

return M
