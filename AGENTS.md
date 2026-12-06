# Design

## UI

Neovim Buffer / Window / Keymap / Highlight

- Display the home page (search, bookmarks, reading history) in a floating UI
- Home: search zone on the left, bookmarks and recent RFCs on the right
- Wrap full RFC titles in lists; continuation lines align with the title column
- Show the index update date and last check date in the empty search results
- Show a cache icon at the left edge of cached bookmarks and recent RFCs
- Initial focus is the search prompt in normal mode; `i` / `a` starts insert
- Display the search prompt, search results, bookmarks, and recent RFCs in separate windows
- Display a browser-like tab bar at the top
- Surround the whole UI with an outer frame titled "RFC Browser"
- Size the whole UI as a percentage of the editor with `window_percent` (default 100)
- Always show key help at the bottom of the RFCBrowser windows
- Display the body and table of contents side by side in floating windows (borders touch)
- Show RFC metadata and related RFCs in a modal panel (`M`)
- Hide the table of contents and prioritize the body when the screen is narrow
- Keep the table of contents in sync with the body cursor
- Use extmarks for headings, emphasis, links, and requirement keywords
- Keep link information in Lua and jump with `<CR>`
- Keep the z-order below notifications and other plugins
  - `ui/zindex.lua`: FRAME 10 / CONTENT 20 / CHROME 30 / MODAL 40 / MODAL_HELP 41
- Internal links use `Identifier` + underline; external links use `#5FAFFF` + underline

## Reader

RFC rendering, table of contents, and references

- Parse XML / HTML bodies into an AST before rendering
- Format TXT with a line-based renderer
- Wrap paragraphs to the window width
- Keep figures (artwork) and tables unwrapped
- Resolve `xref` to section numbers and reference labels
- Highlight only followable links; xrefs without a target (e.g. figures, tables) are not highlighted
- Save the reading position per RFC on tab switch and exit; resume from Recent / Bookmarks

## Core

RFC fetching, XML / HTML parsing, and data conversion

- `lua/rfc-browser/core/fetch.lua`: HTTP fetching via curl
- `lua/rfc-browser/core/cache.lua`: cache reads and writes
- `lua/rfc-browser/core/index.lua`: index fetching, ETag checks, search, and related-RFC lookup
- `lua/rfc-browser/core/rfc.lua`: body fetching and XML → HTML → TXT fallback
- `lua/rfc-browser/core/store.lua`: bookmarks, reading history, and reading positions
- `lua/rfc-browser/core/fuzzy.lua`: fzy-style fuzzy matching with two-stage scoring
- `lua/rfc-browser/core/link.lua`: link resolution and internal/external classification
- `lua/rfc-browser/xml/parser.lua`: dependency-free XML parser
- `lua/rfc-browser/render/ast.lua`: xml2rfc v3 AST conversion
- `lua/rfc-browser/html/ast.lua`: RFC HTML AST conversion
- `lua/rfc-browser/render/text.lua`: text lines + extmark generation
- `lua/rfc-browser/render/txt.lua`: plain-text RFC formatting
- `lua/rfc-browser/render/highlight.lua`: BCP 14 keyword highlighting

## UI Modules

- `lua/rfc-browser/ui/tabs.lua`: tab management and restoration
- `lua/rfc-browser/ui/tabbar.lua`: tab bar rendering
- `lua/rfc-browser/ui/frame.lua`: outer frame and inner area layout
- `lua/rfc-browser/ui/zindex.lua`: window layer constants
- `lua/rfc-browser/ui/home.lua`: home page
- `lua/rfc-browser/ui/viewer.lua`: body + table of contents
- `lua/rfc-browser/ui/filter.lua`: Status / Stream / Hide obsoleted filters
- `lua/rfc-browser/ui/meta.lua`: RFC metadata and related RFCs
- `lua/rfc-browser/ui/actions.lua`: jumps, links, bookmarks, and cache actions
- `lua/rfc-browser/ui/footer.lua`: key help

## Search

- Numeric query: exact or prefix match on the RFC number
- Text query: fzy-style fuzzy match on titles (subsequence matching)
- Multiple words: AND across words, order independent
- Metadata prefixes: `author:` / `area:` / `wg:` / `doi:` filter entries (case-insensitive substring, quotes allow spaces)
- Prefix completion uses unique index field values; `doi:` completes after 3 characters
- While the completion popup is visible, `<CR>` accepts and `<Tab>` / `<S-Tab>` move through candidates
- Remaining words search titles and numbers
- Rank by score; ties are ordered by RFC number
- Two-stage scoring: a coarse greedy score narrows all entries, then a precise DP scores the top candidates
- Per-title prepare cache (lowercased chars and match bonuses) avoids rebuilding on every keystroke
- Matched characters in result titles are highlighted with `RfcBrowserHomeMatch`
- Numeric queries also highlight the matched prefix in the RFC number

## Links

- Link data comes from XML `xref` / `eref`, HTML `<a href>`, and plain-text RFC references (`RFC 2119`)
- `core/link.lua` owns the rules
  - `rfc_number(target)`: `RFC2119` / rfc-editor URL → RFC number
  - `is_followable(result, target)`: section, reference entry, RFC, `http(s)` / `mailto`
  - `is_external(target)`: RFC, `http(s)` / `mailto`
- Only followable links get a highlight extmark (`ui/viewer.lua: apply_link_marks`)
- Following a link:
  - same-RFC section → jump in the current buffer
  - reference entry → jump to the reference line
  - RFC / rfc-editor URL → open in a new tab (or switch to an existing tab)
  - external URL / mailto → `vim.ui.open`
- Following a link shows a notification (`Opening RFC2119`, `Jumped to Section 5.2`, ...)
- Figures and tables are not jump targets yet, so they are not highlighted

## Keymaps

Footers show only the main keys as chips (`key  description`). The key side uses the active tab color and the description side uses the inactive tab color. The corners have no background and use the background color of their side as the foreground. Press `g?` to list every key for the current buffer.

Keymaps are defined as `{ key, help, desc }` tables in `config.keymaps`. `help` is used in the footer, and `desc` is used for `vim.keymap.set` and the `g?` help window. Both can have `prompt`, `list`, `body`, and `toc` variants as `{ help = ..., desc = ... }`. Use `pair` to merge two keys in the footer (e.g. `<Tab>/<S-Tab>switch window`).

- `g?`: show the keymap help for the current buffer
- `q` / `<C-c>`: close all windows, keep tab state
- `x`: close the current RFC tab (body / table of contents only; not mapped on Home)
- `<Tab>` / `<S-Tab>`: next / previous window
- `<C-b>` / `<C-f>`: jump back / forward
- `g<Tab>` / `g<S-Tab>`: next / previous tab
- `gh`: go to Home
- `i` / `a`: enter insert mode in the search prompt
- `<CR>`: follow the link under the cursor / open the selected entry
- `s`: focus the search prompt (list windows)
- `b` / `r` / `f`: bookmarks / recent / filters (list windows and the search prompt)
- The search prompt is a normal modifiable buffer; `x` and `s` are kept free for normal-mode editing
- `m`: add/remove bookmark, `C`: add/remove cache (body, Bookmarks, and Recent)
- `M`: show RFC metadata and related RFCs

## Notifications

- Use `util.notify()` (wraps `vim.notify` with an `[rfc-browser]` prefix)
- RFCBrowser zindex must stay below 50 so notifications and other plugins appear above it

# Development

```sh
make run   # Start Neovim with the local code
make test  # Dependency-free tests
```

Tests run with `nvim --headless -l`. HTTP and index access are stubbed or use fixtures so tests do not depend on the network.
Coverage includes fuzzy search, link resolution and highlighting, jump history, zindex, frame layout, filters, tabs, home, viewer, and rendering.

# Future Work

- Figure and table jump targets (highlight them once they are followable)
- Full-text search
- Bookmark reordering and tagging
