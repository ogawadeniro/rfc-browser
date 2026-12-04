-- RFCBrowser のフローティングウィンドウの重なり順
-- 通知や他のプラグインのフロート（50 前後）より下に置き、
-- RFCBrowser を起動している間も Vim 全体の表示を邪魔しないようにする
local M = {}

M.FRAME = 10        -- 全体の外枠（最背面）
M.CONTENT = 20      -- 本文・目次・ホーム
M.CHROME = 30       -- タブバー・フッター
M.MODAL = 40        -- フィルターダイアログ
M.MODAL_HELP = 41   -- フィルターのヘルプバー

return M
