-- フローティングUI（本文＋目次）のテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
vim.o.columns = 120
local t = dofile(root .. "/tests/helpers.lua")
local config = require("rfc-browser.config")
config.setup({
    state_file = vim.fn.tempname() .. "/state.json",
    cache_dir = vim.fn.tempname(),
})
local parser = require("rfc-browser.xml.parser")
local ast = require("rfc-browser.render.ast")
local viewer = require("rfc-browser.ui.viewer")

-- ネットワークに依存しないテスト用ドキュメント
local doc = {
    number = 9999,
    format = "xml",
    meta = { title = "Sample RFC" },
    ast = ast.parse(parser.parse(t.fixture(root, "sample.xml"))),
}

-- ウィンドウタイトルを文字列として取り出す
local function win_title(win)
    local chunks = vim.api.nvim_win_get_config(win).title or {}
    local out = {}
    for _, chunk in ipairs(chunks) do
        out[#out + 1] = tostring(chunk[1] or "")
    end
    return table.concat(out)
end

local parent = vim.api.nvim_get_current_win()
local buf = viewer.show(doc, {})
local state = viewer.states[buf]
t.ok(state, "state exists")

-- タイトルにRFCタイトルと取得元フォーマットが分かれて表示されること
local title_text = win_title(state.body_win)
t.contains(title_text, "Sample RFC", "title shows RFC title")
t.contains(title_text, "[XML]", "title shows source format")
t.ok(title_text:find("Sample RFC  %[XML%]"), "source format is separated from title")

-- タイトルにブックマークとキャッシュのアイコンが付く
local store = require("rfc-browser.core.store")
local cache = require("rfc-browser.core.cache")
store.add_bookmark(9999, "Sample RFC")
cache.write("xml/rfc9999.xml", "body")
viewer.refresh_title(buf)
local updated_title = win_title(state.body_win)
t.ok(updated_title:find("", 1, true), "title shows bookmark icon")
t.ok(updated_title:find("󰆓", 1, true), "title shows cache icon")

-- キャッシュ由来でも [cache] テキストは表示しない
doc.from_cache = true
viewer.refresh_title(buf)
t.ok(not win_title(state.body_win):find("[cache]", 1, true), "title has no [cache] text")

-- <CR> で飛べるリンクにハイライトが付いていること
local link_marks = 0
for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, viewer.namespace, 0, -1, { details = true })) do
    if mark[4].hl_group == "RfcBrowserLink" then
        link_marks = link_marks + 1
    end
end
t.ok(link_marks > 0, "link text is highlighted")

-- 実際に飛べるリンクだけがハイライトされること
local link_ui = require("rfc-browser.core.link")
local highlighted = {}
for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(buf, viewer.namespace, 0, -1, { details = true })) do
    if mark[4].hl_group == "RfcBrowserLink" or mark[4].hl_group == "RfcBrowserLinkExternal" then
        highlighted[#highlighted + 1] = mark
    end
end
local followable = {}
for _, link in ipairs(state.result.links) do
    local data = link.user_data or {}
    if link_ui.is_followable(state.result, data.target) then
        followable[#followable + 1] = link
    end
end
t.eq(#highlighted, #followable, "only followable links are highlighted")
for i, link in ipairs(followable) do
    local mark = highlighted[i]
    local data = link.user_data or {}
    local expected = link_ui.is_external(data.target) and "RfcBrowserLinkExternal" or "RfcBrowserLink"
    t.ok(mark, "link highlight exists")
    t.eq(mark[2] + 1, link.line, "link highlight line")
    t.eq(mark[3], link.col, "link highlight col")
    t.eq(mark[4].end_col, link.end_col, "link highlight end_col")
    t.eq(mark[4].hl_group, expected, "link highlight group")
end

-- 飛び先がない fig1 はリンク情報にはあるがハイライトされないこと
local fig_link
for _, link in ipairs(state.result.links) do
    if link.user_data and link.user_data.target == "fig1" then
        fig_link = link
        break
    end
end
t.ok(fig_link, "unfollowable link exists in link data")
local fig_highlighted = false
for _, mark in ipairs(highlighted) do
    if mark[2] + 1 == fig_link.line and mark[3] == fig_link.col then
        fig_highlighted = true
    end
end
t.ok(not fig_highlighted, "unfollowable link is not highlighted")

-- 押せない参照のパターンハイライトは廃止されていること
local ref_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserReference", link = true })
t.eq(ref_hl.link, nil, "reference highlight is removed")

-- 内部リンクと外部リンクはどちらも下線付きで、外部は青系
local internal_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserLink" })
local external_hl = vim.api.nvim_get_hl(0, { name = "RfcBrowserLinkExternal" })
t.ok(internal_hl.underline, "internal link is underlined")
t.ok(external_hl.underline, "external link is underlined")
t.eq(external_hl.fg, 0x5FAFFF, "external link is blue")

-- 画面下部のキーヘルプが表示されていること
t.ok(state.footer, "footer exists")
local footer_cfg = vim.api.nvim_win_get_config(state.footer.win)
t.eq(footer_cfg.relative, "editor", "footer is floating")
t.eq(footer_cfg.focusable, false, "footer is not focusable")
t.ok(vim.wo[state.footer.win].winhighlight:find("RfcBrowserHelp", 1, true), "footer highlight")
local footer_text = table.concat(vim.api.nvim_buf_get_lines(state.footer.buf, 0, -1, false), "\n")
t.ok(footer_text:find("link", 1, true), "footer shows link key")
t.ok(footer_text:find("bookmark", 1, true), "footer shows bookmark key")
t.ok(footer_text:find("cache", 1, true), "footer shows cache key")
t.eq(vim.api.nvim_buf_line_count(state.footer.buf), 2, "footer has two lines")
t.eq(footer_cfg.height, 2, "footer window is two lines")
local footer_lines = vim.api.nvim_buf_get_lines(state.footer.buf, 0, -1, false)
t.ok(footer_lines[1]:find("close tab", 1, true), "close tab is on the first footer line")
t.ok(not footer_lines[2]:find("close tab", 1, true), "close tab is not on the second footer line")
t.ok(footer_lines[1]:find("close browser", 1, true) < footer_lines[1]:find("close tab", 1, true),
    "close browser comes before close tab")

-- 本文と目次が両方フローティングウィンドウであること
local body_cfg = vim.api.nvim_win_get_config(state.body_win)
local toc_cfg = vim.api.nvim_win_get_config(state.toc_win)
t.eq(body_cfg.relative, "editor", "body is floating")
t.eq(toc_cfg.relative, "editor", "toc is floating")
t.eq(body_cfg.zindex, 20, "body is in the content layer")
t.eq(toc_cfg.zindex, 20, "toc is in the content layer")

-- 横に並んでいて、枠と枠の間に隙間がないこと
t.eq(body_cfg.col, toc_cfg.col + toc_cfg.width + 2, "no gap between toc and body")

-- フッターは画面全体ではなくRFCBrowserの内側幅に合わせること
local left_border = state.layout.show_toc and toc_cfg.col or body_cfg.col
local right_border = body_cfg.col + body_cfg.width + 1
t.eq(footer_cfg.col, left_border, "footer aligns with RFCBrowser left edge")
t.eq(footer_cfg.width, right_border - left_border + 1, "footer aligns with RFCBrowser width")
t.eq(footer_cfg.row, body_cfg.row + body_cfg.height + 2, "footer touches body border")
t.ok(footer_cfg.row + 1 < vim.o.lines - vim.o.cmdheight, "footer is inside the frame")
t.eq(state.layout.tabbar.row + 1, state.layout.body.row, "tabbar touches window border")
t.eq(state.layout.tabbar.width, state.layout.footer.width, "tabbar width")
t.eq(state.layout.tabbar.col, state.layout.toc.col, "tabbar left aligns with window")

-- 本文バッファには目次を含めない
for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    t.ok(not line:find("Table of Contents", 1, true), "body has no inline toc")
end

-- 目次バッファの行数がセクション数と一致すること
t.eq(vim.api.nvim_buf_line_count(state.toc_buf), #state.result.sections, "toc line count")

-- C-n で本文と目次を移動できること
vim.api.nvim_set_current_win(state.body_win)
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Tab>", true, false, true), "x", false)
t.eq(vim.api.nvim_get_current_win(), state.toc_win, "Tab moves body to toc")
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Tab>", true, false, true), "x", false)
t.eq(vim.api.nvim_get_current_win(), state.body_win, "Tab moves toc to body")

-- 目次の <CR> で本文のセクションへジャンプすること
local index = math.min(3, #state.result.sections)
local section = state.result.sections[index]
viewer.focus_toc(buf)
footer_text = table.concat(vim.api.nvim_buf_get_lines(state.footer.buf, 0, -1, false), "\n")
t.ok(footer_text:find("jump", 1, true), "footer shows toc help")
vim.api.nvim_win_set_cursor(state.toc_win, { index, 0 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<CR>", true, false, true), "x", false)
t.eq(vim.api.nvim_get_current_win(), state.body_win, "focus returns to body")
t.eq(vim.api.nvim_win_get_cursor(state.body_win)[1], section.line, "toc jump line")
footer_text = table.concat(vim.api.nvim_buf_get_lines(state.footer.buf, 0, -1, false), "\n")
t.ok(footer_text:find("link", 1, true), "footer returns to body help")

-- 本文のカーソル移動に目次が追従すること
local sync_index = #state.result.sections
vim.api.nvim_win_set_cursor(state.body_win, { state.result.sections[sync_index].line, 0 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
t.eq(vim.api.nvim_win_get_cursor(state.toc_win)[1], sync_index, "toc follows body")

-- q で単体表示の本文・目次を閉じること
vim.api.nvim_set_current_win(state.body_win)
vim.api.nvim_feedkeys("q", "x", false)
t.ok(not state.body_win or not vim.api.nvim_win_is_valid(state.body_win), "body closed")
t.ok(not state.toc_win or not vim.api.nvim_win_is_valid(state.toc_win), "toc closed")
t.ok(not state.footer or not vim.api.nvim_win_is_valid(state.footer.win), "footer closed")
t.eq(viewer.states[buf], nil, "state cleared")
t.eq(vim.api.nvim_get_current_win(), parent, "focus returns to parent")

-- width オプションが本文幅に反映されること
local buf2 = viewer.show(doc, { width = 50 })
local state2 = viewer.states[buf2]
t.eq(state2.width, 50, "content width")
t.eq(vim.api.nvim_win_get_config(state2.body_win).width, 52, "window width includes padding")
viewer.close(buf2)

print("ui_test: ok")
