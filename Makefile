.PHONY: run

# ローカルのコードを優先して起動する（開発用）
run:
	nvim --cmd "set rtp^=$(CURDIR)"
