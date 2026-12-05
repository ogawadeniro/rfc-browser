-- fzy 方式の曖昧検索スコアラーのテスト
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.rtp:prepend(root)
local t = dofile(root .. "/tests/helpers.lua")
local fuzzy = require("rfc-browser.core.fuzzy")

-- 部分列としてマッチするか
t.ok(fuzzy.has_match("htsem", "HTTP Semantics"), "subsequence matches")
t.ok(fuzzy.has_match("httpsem", "HTTP Semantics"), "longer subsequence matches")
t.ok(not fuzzy.has_match("zzz", "HTTP Semantics"), "unrelated does not match")
t.ok(not fuzzy.has_match("semhttp", "HTTP Semantics"), "order matters")

-- 完全一致は最高スコア
t.eq(fuzzy.score("HTTP Semantics", "HTTP Semantics"), fuzzy.SCORE_MAX, "exact match is max")
t.eq(fuzzy.score("HTTP", "HTTP"), fuzzy.SCORE_MAX, "case insensitive exact match")

-- 連続一致は非連続一致より高い
local consecutive = fuzzy.score("sem", "Semantics")
local spread = fuzzy.score("sem", "Sxexmx")
t.ok(consecutive and spread, "both fuzzy matches exist")
t.ok(consecutive > spread, "consecutive match scores higher")

-- 先頭一致は途中一致より高い
local prefix = fuzzy.score("http", "HTTP Semantics")
local inner = fuzzy.score("http", "Everything about HTTP")
t.ok(prefix and inner, "prefix and inner matches exist")
t.ok(prefix > inner, "prefix match scores higher")

-- 単語の先頭は単語の途中より高い
local word_start = fuzzy.score("sem", "HTTP Semantics")
local word_middle = fuzzy.score("sem", "HTTP Xsemantics")
t.ok(word_start and word_middle, "word start and middle matches exist")
t.ok(word_start > word_middle, "word start scores higher")

-- 複数トークンはAND検索で、順序は問わない
t.ok(fuzzy.match_query("http sem", "HTTP Semantics"), "multiple tokens match")
t.ok(fuzzy.match_query("sem http", "HTTP Semantics"), "token order does not matter")
t.eq(fuzzy.match_query("http zzz", "HTTP Semantics"), nil, "all tokens are required")
t.eq(fuzzy.match_query("", "HTTP Semantics"), nil, "empty query does not match")

-- マッチ位置を返す
t.eq(table.concat(fuzzy.match_positions("http", "HTTP Semantics"), ","), "1,2,3,4", "positions of prefix match")
t.eq(table.concat(fuzzy.match_positions("sem", "HTTP Semantics"), ","), "6,7,8", "positions prefer word start")
t.eq(table.concat(fuzzy.query_match_positions("http sem", "HTTP Semantics"), ","), "1,2,3,4,6,7,8", "positions of multiple tokens")
t.eq(#fuzzy.query_match_positions("zzz", "HTTP Semantics"), 0, "no positions when unmatched")
-- 単語先頭を優先すると後続が一致できなくなる場合は最初の出現に戻す
t.eq(table.concat(fuzzy.match_positions("ab", "xab a"), ","), "2,3", "positions fall back when word start breaks the rest")
t.eq(table.concat(fuzzy.match_positions("sem", "xsem Semantic"), ","), "6,7,8", "positions use a safe word start")

-- 粗スコアも同じAND条件で候補を返す
t.ok(fuzzy.coarse_match_query("http sem", "HTTP Semantics"), "coarse multiple tokens match")
t.eq(fuzzy.coarse_match_query("http zzz", "HTTP Semantics"), nil, "coarse requires all tokens")

print("fuzzy_test: ok")
