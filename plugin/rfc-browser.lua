-- プラグイン読み込み時のフック
if vim.g.loaded_rfc_browser then
    return
end
vim.g.loaded_rfc_browser = true

-- :RFCBrowser {番号} [xml|txt]
-- 引数なし、または home の場合はトップページを開く
vim.api.nvim_create_user_command("RFCBrowser", function(args)
    local parts = vim.split(vim.trim(args.args), "%s+", { trimempty = true })
    local input = parts[1]

    -- サブコマンド
    if input == "refresh" then
        require("rfc-browser").refresh()
        return
    end
    if not input or input == "" or input == "home" then
        require("rfc-browser").home()
        return
    end

    local opts = {}
    if parts[2] == "txt" or parts[2] == "xml" or parts[2] == "html" then
        opts.format = parts[2]
    end

    require("rfc-browser").open(input, opts)
end, {
    nargs = "*",
    desc = "Open the home page / Open an RFC (e.g. :RFCBrowser 9110)",
})
