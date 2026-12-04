-- プラグイン読み込み時のフック
if vim.g.loaded_rfc_browser then
    return
end
vim.g.loaded_rfc_browser = true

-- :RFCBrowser {番号} [xml|txt]
-- 引数なしの場合はカーソル下の単語をRFC番号として扱う
vim.api.nvim_create_user_command("RFCBrowser", function(args)
    local parts = vim.split(vim.trim(args.args), "%s+", { trimempty = true })
    local input = parts[1]

    -- サブコマンド
    if input == "refresh" then
        require("rfc-browser").refresh()
        return
    end

    if not input or input == "" then
        input = vim.fn.expand("<cword>")
    end

    local opts = {}
    if parts[2] == "txt" or parts[2] == "xml" then
        opts.format = parts[2]
    end

    require("rfc-browser").open(input, opts)
end, {
    nargs = "*",
    desc = "RFCを開く（例: :RFCBrowser 9110）",
})
