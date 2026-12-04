-- プラグイン読み込み時のフック
if vim.g.loaded_rfc_browser then
    return
end
vim.g.loaded_rfc_browser = true

vim.api.nvim_create_user_command("RFCBrowser", function()
end, {
    nargs = "?",
    desc = "",
})
