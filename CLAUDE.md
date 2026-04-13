# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

A SwiftUI iOS app for managing a personal home book library. Books are stored as individual Obsidian-compatible Markdown files saved to iCloud (with local Documents fallback).

## App Structure

Four tabs at the bottom (Search tab was removed — search lives inside the Books tab):

- **Home** — Dashboard with five sections, each capped at 5 rows with a "Show All N Books" button when more exist. Tapping "Show All" switches to the Books tab with filters pre-applied. Author/series taps on rows also switch to Books tab with scoped search + status filter + series presence applied.
  - *Reading*: `readingStatus == .reading`
  - *Series — Unread*: Lowest-numbered `.unread` book above the highest-finished volume, one per series
  - *Series — To Purchase*: Lowest-numbered `.wantToBuy` book per series regardless of reading progress
  - *Standalone — Unread*: `.unread` books with no series
  - *Standalone — To Purchase*: `.wantToBuy` books with no series
- **Books** — Searchable, sortable, filterable list. Custom inline search bar (NOT `.searchable()` — broken on iOS 26). Sort: Title A–Z, Date Added, Publish Date, Series Order. Filter menu shows three labeled submenus (Sort / Status / Series) plus Reset Filters. Tap row → `BookDetailView`. Swipe to delete. Bulk edit via "Select".
- **Scan** — Barcode scanner (top ~42% camera, bottom ~58% results). Looks up metadata via Open Library first, Google Books as fallback. Shows status and series pickers on the result card.
- **Settings** — Series management (summary row → `SeriesManagementView`). Storage and API info stubs.

## Data Model

### `Book` struct (`Models/Book.swift`)
All fields optional except `id`, `title`, `authors`, `readingStatus`, `dateAdded`, `tags`.

Fields stored in YAML frontmatter:
- `id` (UUID), `title`, `authors` (array), `isbn`
- `series`, `seriesVolume` (Int)
- `description`, `coverImageURL`
- `publishDate` (String, as returned by API — may be "1984", "2025-12-30", or "April 6, 2010". Always extract year with regex `\b([12]\d{3})\b` for display.)
- `sourceURL` (Open Library or Google Books page URL)
- `readingStatus`: `unread` | `reading` | `finished` | `wantToBuy`
- `dateAdded` (full ISO8601 timestamp since migration; older files have date-only — parser handles both)
- `dateFinished`
- `tags` (array)

`Book.init` is marked `nonisolated` to allow construction inside `Task.detached` (required by `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` build setting).

### `ReadingStatus` enum
- `.unread` — `book.closed` icon, secondary color
- `.reading` — `book.fill` icon, blue  ← NOT `book.open` (doesn't exist in SF Symbols)
- `.finished` — `checkmark.seal.fill` icon, green
- `.wantToBuy` — `cart` icon, orange  ← for books seen in a shop but not yet purchased

### Markdown file format
Filename: `Author - Title.md` (sanitized, unsafe characters replaced with `-`).

```yaml
---
id: <UUID>
title: "Title"
authors:
  - "Author Name"
isbn: "9780000000000"
coverImageURL: "https://..."
publishDate: "1984"
sourceURL: "https://openlibrary.org/..."
status: unread
dateAdded: 2026-04-13T14:32:07Z
---

Description text here.
```

**Critical parsing note**: `"authors:"` key has an empty value after the colon. The YAML parser uses `split(separator:maxSplits:omittingEmptySubsequences: false)` to handle this — do NOT simplify to the default `split` behavior or authors will silently fail to parse on reload.

**dateAdded format**: New files use `.withInternetDateTime` (full timestamp). Legacy files use `.withFullDate` (date only). Parser tries full timestamp first, falls back to date-only. Do not change to date-only — it breaks same-day ordering.

## Architecture

### Swift Concurrency
- Build settings: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`
- All types are implicitly `@MainActor` unless explicitly marked `nonisolated`
- `@Observable` macro (not `ObservableObject`) — use `@Environment(BookLibrary.self)` in views, `@State private var library = BookLibrary()` in the App entry point
- AVFoundation: `@preconcurrency import AVFoundation`, camera session properties as `nonisolated let`
- File I/O runs in `Task.detached(priority: .userInitiated)`

### Key classes
- **`AppState`** (`Models/AppState.swift`) — `@Observable` singleton injected at app root. Holds `selectedTab: Int` and two optional deep-link payloads:
  - `pendingBooksFilter: BooksDeepLink?` — set by HomeView "Show All" buttons, consumed by `BooksView.onChange`
  - `pendingSearch: PendingSearch?` — set by HomeView author/series taps, consumed by `BooksView.onChange`. Carries `text`, `isAuthor`, `statusFilter`, `useSeriesOrder`, `seriesHint`.
- **`BookLibrary`** (`Models/BookLibrary.swift`) — `@Observable` in-memory store. Sorted alphabetically by title. Computed arrays: `currentlyReading`, `seriesNextUp`, `seriesToPurchase`, `standaloneUnread`, `standaloneToBuy`. Maintains `userDefinedSeries: Set<String>` (persisted to `UserDefaults` key `"userDefinedSeries"`).
- **`MarkdownBookRepository`** (`Services/MarkdownBookRepository.swift`) — implements `BookRepository`. `encode()` and `parse()` are `nonisolated static`. String helpers are `nonisolated private static` methods on the class — NOT String extensions.
- **`BookLookupService`** (`Services/BookLookupService.swift`) — Open Library (`jscmd=data`) first, Google Books fallback.
- **`BookSearchService`** (`Services/BookSearchService.swift`) — Open Library `search.json`. Supports pagination via `offset` param. Returns `(results: [BookSearchResult], hasMore: Bool)`. Page size: 15. `SearchScope` enum has been removed — `search(title: String = "", author: String = "", offset: Int = 0)` accepts separate named parameters; both can be non-empty for combined searches.
- **`BarcodeScannerViewModel`** (`Views/Scan/BarcodeScannerViewModel.swift`) — `@MainActor` class. `startSession()` checks `!s.inputs.isEmpty` to avoid double-configuring on tab switch.

### Series management in `BookLibrary`
- `allSeries` — derived from books + `userDefinedSeries`, sorted
- `addSeries(_ name:)` — adds to `userDefinedSeries` + UserDefaults; no-op if already exists
- `renameSeries(from:to:)` — updates all affected books + `userDefinedSeries`
- `removeSeries(_ name:)` — clears series from all affected books + removes from `userDefinedSeries`

### API data captured
From Open Library: title, authors, description, cover image URL, publish date, source URL.
From Google Books: title, authors, description, thumbnail (http→https forced, `&edge=curl` stripped), publishedDate, previewLink.
Series info is NOT reliably available from either API — entered manually in `BookDetailView`.

**Title/author/cover consistency**: When adding via `AddBookSheet`, the search result's `title`, `authors`, and `coverURL` always override the ISBN lookup's values. The ISBN lookup may return a foreign-language edition; the user chose the search result row, so that data takes precedence.

### Storage & iCloud sync
- Primary: iCloud Drive container (`FileManager.url(forUbiquityContainerIdentifier: nil)` + `Documents/BookshelfManager/`)
- Fallback: local Documents directory + `BookshelfManager/`
- iCloud capability + container `iCloud.com.paulmenard.BookshelfManager` must be enabled in Xcode. `NSUbiquitousContainers` key in target Info with `NSUbiquitousContainerIsDocumentScopePublic = YES` makes the folder visible in Files app (only effective for App Store / TestFlight builds, not dev sideloads).
- **File coordinator**: All reads use `NSFileCoordinator.coordinate(readingItemAt:options:.withoutChanges:)`, all writes/deletes use matching write coordination.
- **Change observer**: `BookLibrary.startICloudObserver()` (called once after first successful `load()`) starts an `NSMetadataQuery` watching `*.md` in `NSMetadataQueryUbiquitousDocumentsScope`. Debounced 500ms reload on change.
- **Self-trigger prevention**: `add()`, `update()`, `delete()` call `metadataQuery?.disableUpdates()` / `defer { metadataQuery?.enableUpdates() }`.
- **Mac testing path**: `~/Library/Mobile Documents/iCloud~com~paulmenard~BookshelfManager/Documents/BookshelfManager/`

## Views

### `BooksView`
- Custom inline search bar (VStack: text field + segmented picker) — `.searchable()` + `.searchScopes()` do NOT render on iOS 26; do not use them
- `SearchField` enum: `.all`, `.title`, `.author`, `.series` (no ISBN — ISBN search is handled in `AddBookSheet`)
- `SortOrder` enum: `.title`, `.dateAdded`, `.publishDate` (newest first, nil last), `.seriesOrder`
- `SeriesPresence` enum: `.any`, `.hasSeries`, `.noSeries` — has a `label` computed property
- Filter menu: three labeled submenus ("Sort: X", "Status: X", "Series: X") each opening sideways with inline `Picker`. "Reset Filters" button at bottom, disabled when already at defaults.
- `isFiltered` — true when any of status, sort, or series presence is non-default
- Deep-link consumption via `.onChange(of: appState.pendingBooksFilter)` and `.onChange(of: appState.pendingSearch)`. `applyDeepLink(_:)` resets search state before applying filters.
- `@FocusState` for keyboard; `.scrollDismissesKeyboard(.immediately)` on List. Do NOT add `.onTapGesture` to List.
- **Bulk edit**: "All/None" top-left, "Cancel" top-right (Apple Mail pattern). Bottom `safeAreaInset` bar: Set Status, Set Series, Delete. Swipe-to-delete guarded with `guard !isSelecting`. Tab bar hidden during bulk edit via `.toolbar(isSelecting ? .hidden : .visible, for: .tabBar)`.
- **Bulk series menu**: Opens upward (bottom bar), so iOS reverses visual order. Code order is: New Series → existing series (reversed) → None — this renders visually as None at top, series alphabetical, New Series at bottom.

### `BookDetailView`
- Editable fields: reading status (menu Picker with color label), series name, series volume, ISBN (`TextField` — empty for manually-added books), publish date (`TextField` — freeform string), description (`TextEditor`)
- Read-only in header: title, authors, publish date display
- Source URL opens via `Link`
- Save button: "Save" → "Saved ✓" (green, 1.5s). `onDisappear` also saves.

### `AddBookSheet`
- Fully self-contained — no bindings from parent. `var initialISBN: String = ""` pre-populates the ISBN field when launched from Scan tab's "not found" state.
- **Search form**: Three fields — ISBN, Title, Author. `extractISBN(from:)` strips hyphens/spaces and validates 10 or 13 digits. `performSearch()`: valid ISBN → `BookLookupService.lookup`; otherwise → `BookSearchService.search(title:author:)`.
- **Results**: pushed via `navigationDestination(isPresented: $showingResults)` inside the sheet's own `NavigationStack`. Status + Series selectors live in a `safeAreaInset(edge: .bottom)` bar on the results view (avoids `_UIReparentingView` warnings that occur with `Menu` inside `navigationDestination`).
- **"Add Manually" button**: `square.and.pencil` icon in top-right toolbar (hidden when manual form is showing). Pre-populates Title/Author from search fields if non-empty.
- **Manual form**: `ScrollView + VStack` (NOT `Form` — `Menu` inside UITableView-backed `Form` triggers `_UIReparentingView` warnings). Fields: Title, Author, Publish Date (freeform), Status (menu), Series (menu). "Done" toolbar button hidden while manual form is visible.
- **Pagination**: `currentOffset`, `hasMore` state. "Load More" button at bottom of results when `hasMore == true`. Page size 15.
- Title/authors/cover from search result always override ISBN lookup values (ISBN lookup may return foreign edition).
- "Add as" status picker shares `@AppStorage("scanDefaultStatus")` with Scan tab.
- `.alert("New Series", ...)` is on the top-level `Group` in `body` so it fires in all contexts (search results and manual form).
- Series menu persists within session, resets on Done.

### `BookRowView`
- `onAuthorTap: (() -> Void)?` and `onSeriesTap: (() -> Void)?` — nil in HomeView, wired in BooksView
- Cover placeholder: title initials on hashed-color background (articles "a/an/the" skipped). Do NOT use `book.closed` icon.
- Row layout (top to bottom): title → "YEAR · Author" on one line (year extracted via `/\b([12]\d{3})\b/` regex from any publishDate format) → series label
- Status badge for ALL statuses (Unread dimmed, others color-coded)

### `BookScanResultView`
- `@Binding var addStatus: ReadingStatus` and `@Binding var addSeries: String?` — owned by `ScanView`
- Status and series pickers shown only when `!alreadyOwned && onAdd != nil`
- Series selection persists between scans; resets only when user leaves the tab

### Series menu conventions (all views)
All series menus follow the same visual order: **None** at top → existing series alphabetical → **New Series** at bottom. Label text is `Label("New Series", systemImage: "plus")` — no "+" in the text string (icon provides the visual). Exception: `BooksView` bulk edit menu code order is **reversed** because the menu opens upward from the bottom bar (iOS reverses visual order for upward-opening menus).

### `HomeView`
- Five `List` sections, each capped at 5 items
- "Show All N Books" button at bottom of section when `books.count > 5` — sets `appState.pendingBooksFilter` + `appState.selectedTab = 1`
- Author/series taps on rows set `appState.pendingSearch` (with `statusFilter`, `useSeriesOrder`, `seriesHint` derived from the book and section) + `appState.selectedTab = 1`
- `seriesNextUp`: ≥1 finished **or reading** book required; finds lowest `.unread` above the highest finished-or-reading volume; `.wantToBuy` excluded
- `seriesToPurchase`: lowest `.wantToBuy` per series; no reading prerequisite
- **Data integrity**: Series grouping is exact-string. Typos create separate groups. Use Settings → Series rename to consolidate.

### `SettingsView`
- Series section: single NavigationLink row showing "N series · N books" → `SeriesManagementView`
- Storage and Barcode Lookup: informational stubs only

### `SeriesManagementView`
- Custom search bar, `filteredSeries` computed from `localizedCaseInsensitiveContains`
- Tap to rename (alert); swipe to delete individual series
- **Bulk edit**: "Select"/"All"/"None"/"Cancel", bottom delete bar, confirmation dialog
- **"+" button**: creates standalone series via `library.addSeries(_:)`; duplicate silently ignored

## Build & Test Commands

```bash
# Build from command line
xcodebuild -scheme BookshelfManager -sdk iphonesimulator build

# Run tests
xcodebuild test -scheme BookshelfManager -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Known Limitations / Pending Features

- **iCloud download-on-demand** — files evicted from local cache by iCloud may fail silently on read. `ubiquitousItemDownloadingStatus` check + `startDownloadingUbiquitousItem` not yet implemented.
- **iCloud status in Settings** — availability flag and resolved storage path not yet surfaced in UI.
- **Storage backends** — S3 and Dropbox deferred; both would implement the existing `BookRepository` protocol.
- **Barcode Lookup API** — Open Library + Google Books only. Goodreads and similar have discontinued public APIs.
- **`.searchScopes()` on iOS 26** — confirmed broken. Custom inline search bar is the permanent workaround. Do not attempt to revert to the native API.
