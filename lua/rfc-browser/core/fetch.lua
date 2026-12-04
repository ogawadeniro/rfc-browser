-- HTTP取得（curl）とキャッシュを組み合わせるモジュール
local config = require("rfc-browser.config")
local cache = require("rfc-browser.core.cache")
local util = require("rfc-browser.util")

local M = {}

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
                cb(("取得に失敗しました (%s) %s"):format(obj.code, stderr), nil)
                return
            end
            cb(nil, obj.stdout)
        end)
    end)
    if not ok then
        cb("curl を起動できませんでした: " .. tostring(err), nil)
    end
end

-- キャッシュ優先で取得する。
-- cb(err, body, from_cache)
-- ttl が nil ならキャッシュは無期限に有効。
function M.cached(key, url, ttl, cb)
    local data = cache.read(key)
    local age = cache.age(key)

    -- キャッシュが新しければそのまま使う
    if data and (ttl == nil or (age and age <= ttl)) then
        return cb(nil, data, true)
    end

    M.fetch(url, function(err, body)
        if err then
            -- 通信に失敗しても古いキャッシュがあれば使う
            if data then
                util.notify("キャッシュを使用します（" .. err .. "）", vim.log.levels.WARN)
                return cb(nil, data, true)
            end
            return cb(err, nil, false)
        end
        cache.write(key, body)
        cb(nil, body, false)
    end)
end

return M
