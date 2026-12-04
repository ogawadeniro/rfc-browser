
# Design

## UI

Neovim Buffer / Window / Keymap / Highlight

- Display the home page (search, bookmarks, reading history) in a floating UI
- Display the search prompt, search results, bookmarks, and recent RFCs in separate windows
- Display a browser-like tab bar at the top
- Always show key help at the bottom of the RFCBrowser windows
- Display the body and table of contents side by side in floating windows (borders touch)
- Hide the table of contents and prioritize the body when the screen is narrow
- Keep the table of contents in sync with the body cursor
- Use extmarks for headings, emphasis, links, and requirement keywords
- Keep link information in Lua and jump with `<CR>`

## Reader

RFC rendering, table of contents, and references

- Parse XML / HTML bodies into an AST before rendering
- Format TXT with a line-based renderer
- Wrap paragraphs to the window width
- Keep figures (artwork) and tables unwrapped
- Resolve `xref` to section numbers and reference labels

## Core

RFC fetching, XML / HTML parsing, and data conversion

- `lua/rfc-browser/core/fetch.lua`: HTTP fetching via curl
- `lua/rfc-browser/core/cache.lua`: cache reads and writes
- `lua/rfc-browser/core/index.lua`: index fetching, ETag checks, and search
- `lua/rfc-browser/core/rfc.lua`: body fetching and XML → HTML → TXT fallback
- `lua/rfc-browser/core/store.lua`: bookmarks and reading history
- `lua/rfc-browser/xml/parser.lua`: dependency-free XML parser
- `lua/rfc-browser/render/ast.lua`: xml2rfc v3 AST conversion
- `lua/rfc-browser/html/ast.lua`: RFC HTML AST conversion
- `lua/rfc-browser/render/text.lua`: text lines + extmark generation
- `lua/rfc-browser/render/txt.lua`: plain-text RFC formatting
- `lua/rfc-browser/render/highlight.lua`: BCP 14 keyword and reference highlighting

## UI Modules

- `lua/rfc-browser/ui/tabs.lua`: tab management and restoration
- `lua/rfc-browser/ui/tabbar.lua`: tab bar rendering
- `lua/rfc-browser/ui/home.lua`: home page
- `lua/rfc-browser/ui/viewer.lua`: body + table of contents
- `lua/rfc-browser/ui/actions.lua`: jumps, bookmarks, and cache actions
- `lua/rfc-browser/ui/footer.lua`: key help

# Development

```sh
make run   # Start Neovim with the local code
make test  # Dependency-free tests
```

Tests run with `nvim --headless -l`. HTTP and index access are stubbed or use fixtures so tests do not depend on the network.

# Future Work

- Full-text search
- Bookmark reordering and tagging
- Reverse reference lookup
