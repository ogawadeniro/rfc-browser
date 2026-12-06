# RFC Browser

Read RFC documents inside Neovim.

RFC Browser opens RFCs in a floating UI with browser-like tabs, a searchable
home page, and a synchronized table of contents. It is designed to be used
with a Nerd Font.

## Features

- Search the RFC index by number or title
- Filter results by status, stream, and obsoleted RFCs
- Read the body with a synchronized table of contents
- Follow links to sections, references, other RFCs, and external URLs
- Show RFC metadata and related RFCs (obsoletes / updates / reverse references)
- Keep multiple RFCs open in tabs
- Bookmark RFCs and reopen them from your recent history
- Resume reading from the last section in recent RFCs and bookmarks
- Cache RFC bodies for offline reading
- Jump back and forward through your reading history
- Show every keymap for the current buffer with `g?`

## Requirements

- Neovim 0.10 or later
- `curl`
- A Nerd Font (for the footer and status icons)

## Installation

With lazy.nvim:

```lua
{
    "rfc-browser",
    config = function()
        require("rfc-browser").setup()
    end,
}
```

## Usage

```vim
:RFCBrowser          " Open the home page
:RFCBrowser 9110     " Open RFC 9110
:RFCBrowser RFC9110  " Same as above
:RFCBrowser 2119 txt " Force the TXT format
:RFCBrowser home     " Open the home page
```

If an RFC is already open, its tab is selected instead of opening a duplicate.

## Home

`:RFCBrowser` opens the home page. The search zone is on the left, and
bookmarks and recent RFCs are on the right. The cursor starts in the search
prompt in normal mode.

When the search box is empty, the results area shows the index update date and
the last check date.

Long titles are wrapped. Continuation lines are indented to the title column so
each entry stays easy to scan.

### Search

- Numbers match the RFC number exactly or by prefix (`911`, `9110`)
- Text searches titles with fuzzy matching
- Multiple words are combined with AND (`http semantics`)
- Metadata prefixes filter by field: `author:`, `area:`, `wg:`, `doi:`
  - Examples: `author:fielding`, `author:"Dave Thaler"`, `wg:httpbis 9110`
  - Typing a prefix shows candidates. Use `<C-n>` / `<C-p>` or `<Tab>` / `<S-Tab>`
    to choose, and `<CR>` to accept. `doi:` shows candidates after 3 characters.
- Matched characters are highlighted in the result titles
- Results are ranked by relevance

### Filters

Press `f` to open the filter window.

- Status (multiple selection)
- Stream (multiple selection)
- Hide obsoleted RFCs

Press `Space` to toggle an item, `<CR>` to apply, and `<Esc>` or `q` to cancel.
The icon at the right edge of the search box shows whether filters are active.

## Reading

The body and table of contents are displayed side by side. On narrow screens
the table of contents is hidden and the body is prioritized.

The reading position is saved when you switch tabs or quit Neovim. Open a
recent RFC or bookmark from the list with `<CR>` to jump back to the saved
section.

The title shows the source format (`[XML]`, `[HTML]`, or `[TXT]`). A bookmark
icon and a cache icon appear at the left edge of the title when the RFC is
bookmarked or cached.

### Metadata

Press `M` to open a metadata panel with the RFC's status, stream, publication
date, authors, area, working group, DOI, page count, formats, and related RFCs.

- `Obsoletes` / `Updates`: RFCs that this RFC replaces or updates
- `Obsoleted by` / `Updated by`: RFCs that replace or update this RFC

Move onto `RFC N` and press `<CR>` to open it. Press `q` or `<Esc>` to close.

### Links

Move the cursor onto a highlighted link and press `<CR>`.

- Section, appendix, figure, and table references jump within the document
- Reference entries jump to the reference list
- RFC references open the RFC in a new tab
- Plain-text RFC references such as `RFC 2119` are also linked
- rfc-editor URLs open inside the plugin
- Other URLs and mail addresses open in your browser or mail client

Internal links and external links use different colors. A notification shows
the destination after following a link.

### BCP 14 keywords

`MUST`, `SHOULD`, `MAY`, and the other BCP 14 keywords are highlighted in
uppercase. Lowercase keywords are not highlighted. Keywords inside code and
artwork are ignored.

## Tabs

- The tab bar is at the top of the window
- The active tab uses the border color as its background
- Opening an already-open RFC switches to its tab
- `tab_limit` controls how many RFC tabs can be open (default: 10)
- When the limit is exceeded, the least recently used tab is closed

## Bookmarks and Recent RFCs

- Press `m` on a recent RFC to add it to bookmarks
- Press `m` on a bookmark to remove it
- Cached RFCs show a `󰆓` icon at the left edge
- Bookmarks and history are stored in `state_file`

## Cache

Press `C` to cache or remove the body of the current RFC. RFC Browser asks for
confirmation before changing the cache.

- Only explicitly cached bodies are saved
- Cached bodies can be read without network access
- Cached RFCs show a `󰆓` icon in the title and in the lists

## Jump History

Press `<C-b>` to go back and `<C-f>` to go forward. The history is shared
across tabs, so you can return to the previous RFC and position.

## Keymap Help

Press `g?` in any RFC Browser window to show every keymap for the current
buffer. Press `q`, `<Esc>`, or `g?` to close the help.

## Keymaps

### Home

| Key | Action |
| --- | --- |
| `i` / `a` | Start typing in the search prompt |
| `<CR>` | Move to search results, or open the selected RFC in a list |
| `<Tab>` / `<S-Tab>` | Switch windows |
| `s` | Move to the search prompt (list windows) |
| `b` | Move to bookmarks |
| `r` | Move to recent RFCs |
| `f` | Open filters |
| `m` | Add a bookmark from recent RFCs; remove a bookmark |
| `C` | Add or remove the body cache in bookmarks / recent RFCs |
| `g<Tab>` / `g<S-Tab>` | Next / previous tab |
| `q` / `<C-c>` | Close all windows and keep the tab state |
| `g?` | Show the keymap help |

`b` / `r` / `f` also work in the search prompt. `x` and `s` are left free in
the prompt for normal-mode editing (`x` deletes a character, `s` substitutes).
The Home tab cannot be closed, so `x` closes other tabs only in the body and
table of contents windows.

### Body

| Key | Action |
| --- | --- |
| `<CR>` | Follow the link under the cursor |
| `]]` / `[[` | Next / previous section |
| `<Tab>` / `<S-Tab>` | Switch to the table of contents |
| `<C-b>` / `<C-f>` | Jump back / forward |
| `m` | Add or remove a bookmark |
| `C` | Add or remove the body cache |
| `M` | Show RFC metadata and related RFCs |
| `g<Tab>` / `g<S-Tab>` | Next / previous tab |
| `gh` | Go to the Home tab |
| `x` | Close the current tab |
| `q` / `<C-c>` | Close all windows and keep the tab state |
| `g?` | Show the keymap help |

### Table of Contents

| Key | Action |
| --- | --- |
| `<CR>` | Jump to the selected section |
| `<Tab>` / `<S-Tab>` | Return to the body |
| `<C-b>` / `<C-f>` | Jump back / forward |
| `M` | Show RFC metadata and related RFCs |
| `g<Tab>` / `g<S-Tab>` | Next / previous tab |
| `gh` | Go to the Home tab |
| `q` / `<C-c>` | Close all windows and keep the tab state |
| `g?` | Show the keymap help |

### Filters

| Key | Action |
| --- | --- |
| `j` / `k` | Move the cursor |
| `gg` / `G` | First / last item |
| `Space` | Toggle the item |
| `<CR>` | Apply and close |
| `<Esc>` / `q` | Cancel |

## Configuration

```lua
require("rfc-browser").setup({
    -- Cache directory
    cache_dir = vim.fn.stdpath("cache") .. "/rfc-browser",
    -- Bookmark/history file. nil uses stdpath("data")/rfc-browser/state.json
    state_file = nil,
    -- Size of the whole UI as a percentage of the editor
    window_percent = 100,
    -- Maximum number of open RFC tabs
    tab_limit = 10,
    -- Number of recent RFCs to keep
    recent_limit = 10,
    -- Maximum number of search results
    search_limit = 30,
    -- Body wrap width. nil follows the window width
    text_width = nil,
    -- Show status-of-memo / copyright, etc.
    show_boilerplate = false,
    -- HTTP timeout in seconds
    request_timeout = 60,
})
```

### Keymaps

All keys are buffer-local and can be changed with `keymaps`.

```lua
require("rfc-browser").setup({
    keymaps = {
        filters = { key = "F" },
        tab_close = { key = "X" },
    },
})
```

Each entry accepts:

- `key`: the key itself
- `help`: the short label shown in the footer
- `desc`: the description used by `g?` and the keymap
- `pair`: another keymap name to show as `key/pair` in the footer

Buffer-specific descriptions can be added with `prompt`, `list`, `body`,
`toc`, `remove`, and `add`.

## Body Formats

RFC Browser uses XML when available, then HTML, then TXT. XML has the richest
structure for sections, references, and figures.

## Storage

Cached bodies are stored under:

```
stdpath("cache")/rfc-browser/
  index.json
  xml/rfc9110.xml
  html/rfc783.html
  txt/rfc2119.txt
```

Bookmarks and reading history are stored in:

```
stdpath("data")/rfc-browser/state.json
```

Networking uses `curl`.

## Sources

- Index: <https://www.rfc-editor.org/rfc-index.xml>
- Bodies:
  - <https://www.rfc-editor.org/rfc/rfc9110.xml>
  - <https://www.rfc-editor.org/rfc/rfc9110.html>
  - <https://www.rfc-editor.org/rfc/rfc9110.txt>
