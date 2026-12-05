-- 表示バッファ内のジャンプや目次を扱うモジュール
local util = require("rfc-browser.util")
local link_ui = require("rfc-browser.core.link")
local history = require("rfc-browser.ui.history")

local M = {}

-- 表示状態を取り出す
local function get_state(buf)
    local viewer = require("rfc-browser.ui.viewer")
    return viewer.states[buf], viewer.namespace
end

-- 指定行へカーソルを移動する
local function jump_to_line(buf, line)
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    pcall(vim.api.nvim_win_set_cursor, win, { math.max(line, 1), 0 })
end

-- ジャンプ後に目次を同期する
local function sync_toc(buf, line)
    local viewer = require("rfc-browser.ui.viewer")
    if viewer.states[buf] then
        viewer.sync_toc(buf, line)
    end
end

-- 現在のRFCタブのカーソル位置を返す
local function current_position()
    local tabs = require("rfc-browser.ui.tabs")
    local entry = tabs.active_entry()
    if not entry or entry.kind ~= "rfc" then
        return nil
    end
    local state = entry.state
    local win = state and state.body_win
    if not win or not vim.api.nvim_win_is_valid(win) then
        return nil
    end
    local cursor = vim.api.nvim_win_get_cursor(win)
    return { number = entry.number, line = cursor[1], col = cursor[2] }
end

-- セクションの表示ラベルを作る
local function section_label(section, fallback)
    if section.number then
        local appendix = section.number:match("^appendix%.(.+)$")
        if appendix then
            return "Appendix " .. appendix:upper()
        end
        return "Section " .. section.number
    end
    return section.title or fallback
end

-- リンク先へジャンプする
function M.jump(buf, target)
    local state = get_state(buf)
    if not state then
        return
    end

    -- RFC参照なら、そのRFCを新しいタブで開く
    local number = link_ui.rfc_number(target)
    if number then
        history.record(current_position())
        util.notify(("Opening RFC%d"):format(number), vim.log.levels.INFO)
        require("rfc-browser").open(number)
        return
    end

    -- セクション
    local section = state.result.section_by_anchor[target]
    if section then
        history.record(current_position())
        jump_to_line(buf, section.line)
        sync_toc(buf, section.line)
        util.notify("Jumped to " .. section_label(section, target), vim.log.levels.INFO)
        return
    end

    -- 参考文献エントリ
    local reference = state.result.reference_lines and state.result.reference_lines[target]
    if reference then
        history.record(current_position())
        jump_to_line(buf, reference)
        sync_toc(buf, reference)
        util.notify("Jumped to [" .. tostring(target) .. "]", vim.log.levels.INFO)
        return
    end

    -- 外部リンク
    if target:match("^https?://") or target:match("^mailto:") then
        vim.ui.open(target)
        util.notify("Opened in the browser", vim.log.levels.INFO)
        return
    end

    util.notify("Link target not found: " .. tostring(target), vim.log.levels.WARN)
end

-- ジャンプ履歴を戻る
function M.back()
    local entry = history.back(current_position())
    if not entry then
        util.notify("No previous location", vim.log.levels.INFO)
        return
    end
    require("rfc-browser").open(entry.number, { line = entry.line, col = entry.col })
end

-- ジャンプ履歴を進む
function M.forward()
    local entry = history.forward(current_position())
    if not entry then
        util.notify("No next location", vim.log.levels.INFO)
        return
    end
    require("rfc-browser").open(entry.number, { line = entry.line, col = entry.col })
end

-- カーソル位置のリンクを開く
function M.follow(buf)
    local state = get_state(buf)
    if not state then
        return
    end

    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    local cursor = vim.api.nvim_win_get_cursor(win)
    local row = cursor[1] - 1
    local col = cursor[2]

    local chosen = nil
    for _, link in ipairs(state.result.links or {}) do
        if link.line - 1 == row then
            local start_col = link.col
            local end_col = link.end_col or start_col
            if col >= start_col and col <= end_col then
                chosen = link.user_data
                break
            end
            chosen = chosen or link.user_data
        end
    end

    if not chosen then
        util.notify("No link under the cursor", vim.log.levels.WARN)
        return
    end

    if chosen.external then
        local number = link_ui.rfc_number(chosen.target)
        if number then
            history.record(current_position())
            util.notify(("Opening RFC%d"):format(number), vim.log.levels.INFO)
            require("rfc-browser").open(number)
        else
            vim.ui.open(chosen.target)
            util.notify("Opened in the browser", vim.log.levels.INFO)
        end
    else
        M.jump(buf, chosen.target)
    end
end

-- 前後のセクションへ移動する
function M.goto_section_offset(buf, direction)
    local state = get_state(buf)
    if not state then
        return
    end

    local win = vim.fn.bufwinid(buf)
    if win == -1 then
        win = vim.api.nvim_get_current_win()
    end
    local line = vim.api.nvim_win_get_cursor(win)[1]
    local sections = state.result.sections

    local target = nil
    if direction > 0 then
        for _, section in ipairs(sections) do
            if section.line > line then
                target = section
                break
            end
        end
    else
        for i = #sections, 1, -1 do
            if sections[i].line < line then
                target = sections[i]
                break
            end
        end
    end

    if not target then
        util.notify(direction > 0 and "No next section" or "No previous section", vim.log.levels.INFO)
        return
    end
    jump_to_line(buf, target.line)
    sync_toc(buf, target.line)
end

-- 目次ウィンドウへフォーカスを移す
function M.open_toc(buf)
    require("rfc-browser.ui.viewer").focus_toc(buf)
end

-- はい / いいえ の確認プロンプトを出す
local function confirm(prompt, on_yes)
    vim.ui.select({ "Yes", "No" }, { prompt = prompt }, function(choice)
        if choice == "Yes" then
            on_yes()
        end
    end)
end

-- 現在のRFCをブックマークへ追加・削除する
function M.toggle_bookmark(buf)
    local state = get_state(buf)
    if not state then
        return
    end

    local doc = state.doc
    local meta = doc.meta or {}
    local title = meta.title
    if not title and doc.ast and doc.ast.front then
        title = doc.ast.front.title
    end

    local store = require("rfc-browser.core.store")
    local added = store.toggle_bookmark(doc.number, title or "")
    if added then
        util.notify(("Added RFC%d to bookmarks"):format(doc.number), vim.log.levels.INFO)
    else
        util.notify(("Removed RFC%d from bookmarks"):format(doc.number), vim.log.levels.INFO)
    end
    require("rfc-browser.ui.viewer").refresh_title(buf)
end

-- 現在のRFC本文のキャッシュを追加・削除する
function M.toggle_cache(buf)
    local state = get_state(buf)
    if not state then
        return
    end

    local viewer = require("rfc-browser.ui.viewer")
    local rfc = require("rfc-browser.core.rfc")
    local doc = state.doc
    local cached = rfc.has_body_cache(doc)

    if cached then
        confirm(("Remove the cached body for RFC%d?"):format(doc.number), function()
            -- 確認中に画面が閉じられていたら何もしない
            if viewer.states[buf] ~= state then
                return
            end
            rfc.uncache_body(doc)
            util.notify(("Removed the body cache for RFC%d"):format(doc.number), vim.log.levels.INFO)
            viewer.refresh_title(buf)
        end)
        return
    end

    confirm(("Cache the body for RFC%d?"):format(doc.number), function()
        if viewer.states[buf] ~= state then
            return
        end
        if rfc.cache_body(doc) then
            util.notify(("Cached the body for RFC%d"):format(doc.number), vim.log.levels.INFO)
        else
            util.notify(("Failed to cache RFC%d"):format(doc.number), vim.log.levels.ERROR)
        end
        viewer.refresh_title(buf)
    end)
end

-- トップページへ戻る
function M.back_home(buf)
    local tabs = require("rfc-browser.ui.tabs")
    if tabs.has_active() then
        return tabs.home_tab()
    end

    local viewer = require("rfc-browser.ui.viewer")
    viewer.close(buf)
    require("rfc-browser.ui.home").open()
end

return M
