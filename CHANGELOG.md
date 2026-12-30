# Changelog

## 1.1.0

- Add editable website shortcuts, pinning and exact matches in Search and Actions.
- Reuse matching Zen tabs and open new tabs in full Zen windows. Fall back to the default browser when Zen is unavailable.
- Retry missed submissions during Zen Glance transitions and avoid opening an extra window when the address bar is temporarily unavailable.
- Handle restored searches and reopen the Zen popup if Ctrl+T closes it during tab lookup.

## 1.0.1

- Draw results, headings and the search prompt with DirectWrite and grayscale antialiasing at the display scale.
- Align the query with the native Windows caret. Preserve native rendering for selection, IME input, complex text and horizontally scrolled queries.
- Add checks for DirectWrite initialization, word deletion and selected text.

## 1.0.0

First public release for Windows 11 x64.

- Search Start menu apps, packaged apps, local files, windows and actions.
- Pin favorites and rank recent launches locally.
- Inspect local ports, copy URLs, tile windows and search Windows clipboard history.
- Use an expanding search bar with native blur, cached rounded edges and keyboard navigation.
- Download a portable ZIP with its runtime and fonts. Configure startup, shortcuts and an optional Projects folder.
