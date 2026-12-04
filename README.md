# Overview

A Neovim plugin for reading RFCs.

Search, read, and bookmark RFCs, and keep multiple RFCs open in tabs at the same time.

## Features

- Search RFCs from the home page (by number or title)
- Bookmark RFCs
- Open RFCs from your recent history
- Keep multiple RFCs open in tabs
- Fall back through XML → HTML → TXT for body content
- Table of contents, section jumps, and reference links
- Highlight BCP 14 keywords (MUST / SHOULD / MAY, etc.)
- Highlight RFC references and Section / Appendix / Table / Figure references
- Check index updates with ETags, falling back to cache when offline
- Cache bodies explicitly with `C` (no automatic body caching by default)

# Requirements

- Neovim 0.10 or later
- `curl`

# Usage

```vim
:RFCBrowser          " Open the home page
:RFCBrowser home     " Open the home page
:RFCBrowser 9110     " Open RFC 9110 in a new tab
:RFCBrowser RFC9110  " Same as above
:RFCBrowser 2119 txt " Force TXT
:RFCBrowser 2119 html " Force HTML
:RFCBrowser refresh  " Re-render the current tab
```

If the same RFC is already open in a tab, the existing tab is selected instead of opening a duplicate.

# Home

Running `:RFCBrowser` with no arguments opens a browser-like home page.

## What You Can Do

- Type in the search prompt to filter RFC search results in real time
- Search by exact or prefix RFC number
- Search by words in the title
- Press `m` on a recent RFC to add it to bookmarks
- Press `m` on a bookmark to remove it

## Keymaps

| Key | Action |
| --- | --- |
| `Tab` / `<S-Tab>` | Move to the next / previous window |
| `s` | Move to the search prompt |
| `<CR>` | In the prompt, move to search results; in lists, open the selected RFC |
| `b` | Move to bookmarks |
| `r` | Move to recent RFCs |
| `m` | Add from recent RFCs; remove from bookmarks |
| `gt` / `gT` | Move to the next / previous tab |
| `q` | Close all windows |

Pressing `q` closes the windows but keeps the tab state. Running `:RFCBrowser` again restores the tabs from before closing.

Tab state is kept until Neovim exits. It is not persisted across sessions.

# Tabs

You can keep multiple RFCs open in browser-like tabs.

- The tab bar appears at the top of RFCBrowser
- The active tab uses the border color as its background; inactive tabs use a different background
- Opening an already-open RFC switches to its existing tab
- The maximum number of RFC tabs is controlled by `tab_limit` (default: 10)
- When the limit is exceeded, the least recently used non-active tab is closed

## Keymaps

| Key | Action |
| --- | --- |
| `gt` | Next tab |
| `gT` | Previous tab |
| `q` | Close the current RFC tab |
| `gh` | Go to the Home tab |

Pressing `q` on the Home tab closes all windows and returns to the original Neovim window.

# RFC Reader

The body and table of contents are displayed side by side in floating windows. When the screen is narrow, the table of contents is hidden and the body is prioritized.

The body window title shows the source format.

```
RFC 9110 · HTTP Semantics  [XML]
RFC 9110 · HTTP Semantics  [HTML] [cache]
```

## Keymaps (Body)

| Key | Action |
| --- | --- |
| `<CR>` | Jump to the link under the cursor |
| `]]` | Next section |
| `[[` | Previous section |
| `Tab` / `gO` | Focus the table of contents |
| `m` | Add or remove a bookmark |
| `C` | Add or remove the body cache (with confirmation) |
| `gt` / `gT` | Move to the next / previous tab |
| `gh` | Go to the Home tab |
| `q` | Close the current tab |

## Keymaps (Table of Contents)

| Key | Action |
| --- | --- |
| `<CR>` | Jump to the selected section |
| `Tab` / `<Esc>` / `gO` | Return to the body |
| `gt` / `gT` | Move to the next / previous tab |
| `gh` | Go to the Home tab |
| `q` | Close the current tab |

## Links and Highlighting

- Highlight links that can be followed with `<CR>`
- Highlight BCP 14 (RFC 2119 / RFC 8174) keywords
  - `MUST` `MUST NOT` `REQUIRED` `SHALL` `SHALL NOT`
  - `SHOULD` `SHOULD NOT` `RECOMMENDED` `NOT RECOMMENDED`
  - `MAY` `OPTIONAL`
- Only all-uppercase forms are highlighted (lowercase `must` is ignored)
- Highlight RFC references and section references
  - `[RFC2119]` `[BCP14]`
  - `RFC 2119` `BCP 14`
  - `Section 5.2` `§5.2`
  - `Appendix A` `Table 1` `Figure 1`
- Keyword highlighting is disabled inside code and artwork

# Configuration

```lua
require("rfc-browser").setup({
    -- Cache directory
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- HTTP timeout (seconds)
    request_timeout = 60,
    -- Body wrap width. nil follows the window width
    -- If the requested width does not fit, hide the table of contents and prioritize the body
    text_width = nil,
    -- Number of recent RFCs to keep
    recent_limit = 10,
    -- Maximum number of search results
    search_limit = 30,
    -- Maximum number of simultaneously open RFC tabs
    tab_limit = 10,
    -- Bookmark/history path. nil uses stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- Show status-of-memo / copyright, etc.
    show_boilerplate = false,
    -- Sources
    index_url = "https://www.rfc-editor.org/rfc-index.xml",
    xml_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.xml"):format(number)
    end,
    html_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.html"):format(number)
    end,
    txt_url = function(number)
        return ("https://www.rfc-editor.org/rfc/rfc%d.txt"):format(number)
    end,
    -- Buffer-local keymaps
    keymaps = {
        follow = "<CR>",
        next_section = "]]",
        prev_section = "[[",
        toc = "gO",
        -- Return to the Home tab
        home = "gh",
        -- Tab operations
        tab_next = "gt",
        tab_prev = "gT",
        tab_close = "q",
        -- Add/remove a bookmark
        bookmark = "m",
        -- Add/remove the body cache (with confirmation)
        cache = "C",
    },
})
```

# Body Formats

XML is richer than HTML for sections, references, and figures, so fall back in `xml -> html -> txt` order.

- Use XML when the RFC has it
- Use HTML when XML is unavailable
- If the HTML is `<pre>`-only HTMLized text, display the HTML source as text
- Use TXT when HTML cannot be fetched or has no content
- The index continues to use XML as its source

# Caching and Networking

## Index

- Save the parsed index to `stdpath("cache")/rfc-browser/index.json`
- Check for updates with ETags on the first use in a session
- Do not re-fetch the index when it has not changed
- Fall back to cache when the network request fails

## Bodies

- Do not automatically save bodies during normal fetching
- Only save bodies explicitly cached with `C`
- Use cached bodies without network access
- Show `[cache]` in the title when a body was read from cache

Storage locations:

```
stdpath("cache")/rfc-browser/
  index.json
  xml/rfc9110.xml
  html/rfc783.html
  txt/rfc2119.txt
```

Bookmarks and reading history are not cache; they are stored here:

```
stdpath("data")/rfc-browser/state.json
```

Networking uses `curl`.

# RFC Sources

- Index

    <https://www.rfc-editor.org/rfc-index.xml>

- Bodies

    <https://www.rfc-editor.org/rfc/rfc9110.xml>
    <https://www.rfc-editor.org/rfc/rfc9110.html>
    <https://www.rfc-editor.org/rfc/rfc9110.txt>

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
