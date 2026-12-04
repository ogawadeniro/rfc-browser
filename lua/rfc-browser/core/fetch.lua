-- HTTP取得（curl）を担当するモジュール
local config = require("rfc-browser.config")

local M = {}

-- ヘッダ文字列を小文字キーのテーブルへ変換する
function M.parse_headers(text)
    local headers = {}
    for line in tostring(text or ""):gmatch("[^\r\n]+") do
        local key, value = line:match("^([%w%-]+):%s*(.-)%s*$")
        if key then
            headers[key:lower()] = value
        end
    end
    return headers
end

-- ファイルを読む。存在しなければ nil
local function read_file(path)
    local fd = io.open(path, "rb")
    if not fd then
        return nil
    end
    local data = fd:read("*a")
    fd:close()
    return data
end

-- テンポラリファイルを片付ける
local function remove_file(path)
    if path then
        pcall(vim.uv.fs_unlink, path)
    end
end

-- curl でURLを取得する。cb(err, body)
function M.fetch(url, cb)
    local timeout = tostring(config.options.request_timeout)
    local ok, err = pcall(vim.system, {
        "curl",
        "-sSLf",
        "--max-time",
        timeout,
        url,
    }, { text = true }, function(obj)
        -- vim.system のコールバックは別スレッド相当なので schedule で戻す
        vim.schedule(function()
            if obj.code ~= 0 then
                local stderr = (obj.stderr or ""):gsub("%s+$", "")
                cb(("Request failed (%s) %s"):format(obj.code, stderr), nil)
                return
            end
            cb(nil, obj.stdout)
        end)
    end)
    if not ok then
        cb("Failed to start curl: " .. tostring(err), nil)
    end
end

-- ヘッダ付きでリクエストする。条件付きGET（If-None-Match）用。
-- opts.headers: 追加ヘッダのテーブル
-- cb(err, body, status, headers)
function M.request(url, opts, cb)
    opts = opts or {}
    local timeout = tostring(opts.timeout or config.options.request_timeout)
    local header_path = vim.fn.tempname()
    local body_path = vim.fn.tempname()

    local args = {
        "curl",
        "-sS",
        "-L",
        "--max-time",
        timeout,
        "-D",
        header_path,
        "-o",
        body_path,
        "-w",
        "%{http_code}",
    }
    for key, value in pairs(opts.headers or {}) do
        table.insert(args, "-H")
        table.insert(args, key .. ": " .. value)
    end
    table.insert(args, url)

    local function cleanup()
        remove_file(header_path)
        remove_file(body_path)
    end

    local ok, err = pcall(vim.system, args, { text = true }, function(obj)
        vim.schedule(function()
            local status = tonumber(vim.trim(obj.stdout or ""))
            local headers = M.parse_headers(read_file(header_path))
            local body = nil

            -- 2xx のときだけ本文を読む（304 は本文なし）
            if status and status >= 200 and status < 300 then
                body = read_file(body_path)
            end
            cleanup()

            if obj.code ~= 0 then
                local stderr = (obj.stderr or ""):gsub("%s+$", "")
                cb(("Request failed (%s) %s"):format(obj.code, stderr), nil, status, headers)
                return
            end
            if status and status >= 400 then
                cb(("HTTP %d"):format(status), nil, status, headers)
                return
            end
            cb(nil, body, status, headers)
        end)
    end)
    if not ok then
        cleanup()
        cb("Failed to start curl: " .. tostring(err), nil, nil, {})
    end
end

return M
