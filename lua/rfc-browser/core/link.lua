-- 本文リンクの解決を扱うモジュール
local M = {}

-- "RFC2119" や rfc-editor の URL から RFC 番号を取り出す
function M.rfc_number(target)
    if not target then
        return nil
    end
    local number = target:match("^[Rr][Ff][Cc]%s*(%d+)$")
    if number then
        return tonumber(number)
    end
    -- rfc-editor の URL も RFC への参照として扱う
    number = target:match("^https?://www%.rfc%-editor%.org/rfc/rfc(%d+)")
    if number then
        return tonumber(number)
    end
    return nil
end

-- リンク先が外部（別RFC・URL・メール）かどうか
function M.is_external(target)
    if not target then
        return false
    end
    if M.rfc_number(target) then
        return true
    end
    if target:match("^https?://") or target:match("^mailto:") then
        return true
    end
    return false
end

-- リンク先が実際に解決できるか
-- result: レンダリング結果（section_by_anchor / reference_lines を持つ）
-- target: xref/eref の target
function M.is_followable(result, target)
    if not target then
        return false
    end
    -- 別RFC
    if M.rfc_number(target) then
        return true
    end
    -- 同一RFC内のセクション
    if result.section_by_anchor and result.section_by_anchor[target] then
        return true
    end
    -- 参考文献エントリ
    if result.reference_lines and result.reference_lines[target] then
        return true
    end
    -- 外部リンク
    if target:match("^https?://") or target:match("^mailto:") then
        return true
    end
    return false
end

return M
