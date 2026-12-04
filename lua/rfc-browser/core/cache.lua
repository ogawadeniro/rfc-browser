-- キャッシュディレクトリの読み書きを担当するモジュール
local config = require("rfc-browser.config")

local M = {}

-- キャッシュ内の絶対パスを返す
function M.path(key)
    return config.options.cache_dir .. "/" .. key
end

-- 親ディレクトリを再帰的に作成する
function M.ensure_dir(path)
    local dir = vim.fs.dirname(path)
    if dir and dir ~= "" then
        vim.fn.mkdir(dir, "p")
    end
end

-- キャッシュから文字列を読む
function M.read(key)
    local fd = io.open(M.path(key), "rb")
    if not fd then
        return nil
    end
    local data = fd:read("*a")
    fd:close()
    return data
end

-- キャッシュへ文字列を書く
function M.write(key, data)
    local path = M.path(key)
    M.ensure_dir(path)
    local fd = io.open(path, "wb")
    if not fd then
        return false
    end
    fd:write(data)
    fd:close()
    return true
end

-- キャッシュファイルが存在するか
function M.exists(key)
    return vim.uv.fs_stat(M.path(key)) ~= nil
end

-- キャッシュファイルの経過秒数。存在しなければ nil
function M.age(key)
    local stat = vim.uv.fs_stat(M.path(key))
    if not stat then
        return nil
    end
    return os.time() - stat.mtime.sec
end

-- キャッシュファイルを削除する
function M.remove(key)
    local path = M.path(key)
    if vim.uv.fs_stat(path) then
        vim.uv.fs_unlink(path)
    end
end

return M
