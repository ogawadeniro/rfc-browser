# 概要

RFCを読むためのプラグイン
Neovim上でRFCを検索、閲覧、ブックマーク可能。

ターミナル版rfcエディターを目指す

# RFC情報源

- base url

    <https://www.ietf.org/ietf-ftp/rfc>

- index

    <https://www.ietf.org/ietf-ftp/rfc/rfc-index.xml>
    <https://www.ietf.org/ietf-ftp/rfc/rfc-index.txt>

# 設計

## UI

Neovim Buffer / Window / Keymap / Highlight

## Search

メタデータ検索・全文検索

## Reader

RFC表示・目次・参照

## Core

RFC取得・XML解析・データ変換・検索処理

## Storage / Network

ローカルキャッシュ・インデックス・HTTP通信
