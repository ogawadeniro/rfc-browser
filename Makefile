.PHONY: run test

# ローカルのコードを優先して起動する（開発用）
run:
	nvim --cmd "set rtp^=$(CURDIR)"

# 依存なしのテストランナー
test:
	@for f in tests/*_test.lua; do \
		echo "== $$f"; \
		nvim --headless -u NONE -l "$$f" || exit 1; \
	done
