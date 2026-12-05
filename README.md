# Overview

A Neovim plugin for reading RFCs.

Search, read, and bookmark RFCs, and keep multiple RFCs open in tabs at the same time.

## Features

- Search RFCs from the home page (by number or title)
- Filter search results by status, stream, and obsoleted RFCs
- Bookmark RFCs
- Open RFCs from your recent history
- Keep multiple RFCs open in tabs
- Surround the whole RFCBrowser UI with a titled frame
- Resize the whole RFCBrowser UI as a percentage of the editor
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

Running `:RFCBrowser` with no arguments opens a browser-like home page. The search zone is on the left; bookmarks and recent RFCs are on the right. Initial focus is in the search prompt in normal mode.

## What You Can Do

- Type in the search prompt to filter RFC search results in real time
- Search by exact or prefix RFC number
- Fuzzy search by title (subsequence matching, prefix and word-start ranking)
- Open the filter window with `f` to choose status/stream and hide obsoleted RFCs
- Press `m` on a recent RFC to add it to bookmarks
- Press `m` on a bookmark to remove it

## Keymaps

| Key | Action |
| --- | --- |
| `<Tab>` / `<S-Tab>` | Move to the next / previous window |
| `g?` | Show the keymap help |
| `i` / `a` | Start editing the search prompt |
| `s` | Move to the search prompt |
| `<CR>` | In the prompt, move to search results; in lists, open the selected RFC |
| `b` | Move to bookmarks |
| `r` | Move to recent RFCs |
| `f` | Open the filter window |
| `m` | Add from recent RFCs; remove from bookmarks |
| `gt` / `gT` | Move to the next / previous tab |
| `q` / `<C-c>` | Close all windows and keep tab state |

Pressing `q` closes the windows but keeps the tab state. Running `:RFCBrowser` again restores the tabs from before closing.

Tab state is kept until Neovim exits. It is not persisted across sessions.

## Filter Window

`f` opens a floating filter window.

| Key | Action |
| --- | --- |
| `j` / `k` | Move the cursor |
| `Space` | Toggle the item under the cursor |
| `Enter` | Apply and close |
| `Esc` / `q` | Cancel |
| `Clear filters` | Clear all filters and keep the window open |

Available filters:

- Status (multiple selection)
- Stream (multiple selection)
- Hide obsoleted RFCs

The filter icon at the right edge of the search box shows whether filters are active.

- `󰈲`: filters are active
- `󱓯`: no filters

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
| `x` | Close the current RFC tab |
| `q` / `<C-c>` | Close all windows and keep tab state |
| `gh` | Go to the Home tab |

`x` is only available on RFC tabs, not on the Home tab.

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
| `<Tab>` / `<S-Tab>` | Focus the table of contents |
| `g?` | Show the keymap help |
| `<C-b>` / `<C-f>` | Jump back / forward |
| `m` | Add or remove a bookmark |
| `C` | Add or remove the body cache (with confirmation) |
| `gt` / `gT` | Move to the next / previous tab |
| `gh` | Go to the Home tab |
| `x` | Close the current tab |
| `q` / `<C-c>` | Close all windows and keep tab state |

## Keymaps (Table of Contents)

| Key | Action |
| --- | --- |
| `<CR>` | Jump to the selected section |
| `<Tab>` / `<S-Tab>` | Return to the body |
| `g?` | Show the keymap help |
| `<C-b>` / `<C-f>` | Jump back / forward |
| `gt` / `gT` | Move to the next / previous tab |
| `gh` | Go to the Home tab |
| `x` | Close the current tab |
| `q` / `<C-c>` | Close all windows and keep tab state |

## Links and Highlighting

- Highlight links that can be followed with `<CR>`
- Press `<CR>` on an RFC reference to open that RFC in a new tab
- rfc-editor URLs also open inside the plugin
- Show a notification after following a link
- Internal and external links use different highlight colors
- Highlight BCP 14 (RFC 2119 / RFC 8174) keywords
  - `MUST` `MUST NOT` `REQUIRED` `SHALL` `SHALL NOT`
  - `SHOULD` `SHOULD NOT` `RECOMMENDED` `NOT RECOMMENDED`
  - `MAY` `OPTIONAL`
- Only all-uppercase forms are highlighted (lowercase `must` is ignored)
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
    -- Size of the whole RFCBrowser UI as a percentage of the editor (default: 100)
    window_percent = 100,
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
        follow = {
            key = "<CR>",
            help = "follow link",
            desc = "RFC: Follow link",
            prompt = { help = "results", desc = "RFC: Search results" },
            list = { help = "open", desc = "RFC: Open selected RFC" },
            toc = { help = "jump", desc = "RFC: Jump to section" },
        },
        -- Show the keymap help for the current buffer
        help = { key = "g?", help = "help", desc = "RFC: Keymap help" },
        -- Open the filter window
        filters = { key = "f", help = "filters", desc = "RFC: Filter by status" },
        -- Move to the search prompt
        search = {
            key = "s",
            help = "search",
            desc = "RFC: Goto the search prompt",
            prompt = { desc = "RFC: Search prompt" },
        },
        -- Move to the bookmarks list
        bookmarks = { key = "b", help = "bookmarks", desc = "RFC: Bookmarks" },
        -- Move to the recent RFC list
        recent = { key = "r", help = "recent", desc = "RFC: Recent RFCs" },
        -- Start typing in the search prompt
        insert = { key = "i", help = "insert search", desc = "RFC: Insert search text" },
        insert_alt = { key = "a", help = "insert search", desc = "RFC: Insert search text" },
        next_section = { key = "]]", help = "next", desc = "RFC: Next section", pair = "prev_section" },
        prev_section = { key = "[[", help = "prev", desc = "RFC: Previous section" },
        -- Window movement
        next_window = {
            key = "<Tab>",
            help = "switch window",
            desc = "RFC: Next window",
            pair = "prev_window",
            body = { help = "toc", desc = "RFC: Table of contents" },
            toc = { help = "body", desc = "RFC: Back to body" },
        },
        prev_window = {
            key = "<S-Tab>",
            help = "previous window",
            desc = "RFC: Previous window",
            body = { help = "toc", desc = "RFC: Table of contents" },
            toc = { help = "body", desc = "RFC: Back to body" },
        },
        -- Jump history
        history_back = { key = "<C-b>", help = "back", desc = "RFC: Jump back", pair = "history_forward" },
        history_forward = { key = "<C-f>", help = "forward", desc = "RFC: Jump forward" },
        -- Return to the Home tab
        home = { key = "gh", help = "home", desc = "RFC: Go to Home tab" },
        -- Tab operations
        tab_next = { key = "gt", help = "next tab", desc = "RFC: Next tab", pair = "tab_prev" },
        tab_prev = { key = "gT", help = "prev tab", desc = "RFC: Previous tab" },
        tab_close = { key = "x", help = "close tab", desc = "RFC: Close tab" },
        -- Close the whole RFCBrowser (tab state is kept)
        close_all = { key = "q", help = "close", desc = "RFC: Close all windows", pair = "close_all_alt" },
        close_all_alt = { key = "<C-c>", help = "close", desc = "RFC: Close all windows" },
        -- Add/remove a bookmark
        bookmark = {
            key = "m",
            help = "bookmark",
            desc = "RFC: Toggle bookmark",
            remove = { help = "remove bookmark", desc = "RFC: Remove bookmark" },
            add = { help = "add bookmark", desc = "RFC: Add bookmark" },
        },
        -- Add/remove the body cache (with confirmation)
        cache = { key = "C", help = "cache", desc = "RFC: Toggle body cache" },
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
