# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

A SwiftUI iOS app for managing a personal home book library. Books are stored as individual Obsidian-compatible Markdown files saved to iCloud (with local Documents fallback).

## App Structure

Four tabs at the bottom (Search tab was removed — search lives inside the Books tab):

- **Home** — Dashboard with three sections:
  - *Reading*: Books with `readingStatus == .reading`
  - *Series — Next Up*: Lowest-numbered `.unread` book above the highest-finished volume, one per series
  - *Series — To Purchase*: Lowest-numbered `.wantToBuy` book in each series regardless of reading progress (surfaces backward gaps — e.g. if you own #7 but need #3, shows #3)
- **Books** — Searchable, sortable, filterable list of all books. Custom inline search bar (NOT `.searchable()` — that API is broken on iOS 26). Sort options: Title A–Z, Date Added, Series Order. Filter by reading status. Tap a row to open `BookDetailView`. Swipe to delete. Bulk edit via "Select" button.
- **Scan** — Barcode scanner (top ~42% camera, bottom ~58% results). Looks up metadata via Open Library first, Google Books as fallback. Shows status and series pickers on the result card — status persists across scans via `@AppStorage`, series persists within the session.
- **Settings** — Series management (summary row → `SeriesManagementView`). Storage and API info stubs.

## Data Model

### `Book` struct (`Models/Book.swift`)
All fields optional except `id`, `title`, `authors`, `readingStatus`, `dateAdded`, `tags`.

Fields stored in YAML frontmatter:
- `id` (UUID), `title`, `authors` (array), `isbn`
- `series`, `seriesVolume` (Int)
- `description`, `coverImageURL`
- `publishDate` (String, as returned by API — may be "1984" or "2025-12-30")
- `sourceURL` (Open Library or Google Books page URL)
- `readingStatus`: `unread` | `reading` | `finished` | `wantToBuy`
- `dateAdded`, `dateFinished`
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
dateAdded: 2026-04-11
---

Description text here.
```

**Critical parsing note**: `"authors:"` key has an empty value after the colon. The YAML parser uses `split(separator:maxSplits:omittingEmptySubsequences: false)` to handle this — do NOT simplify to the default `split` behavior or authors will silently fail to parse on reload.

## Architecture

### Swift Concurrency
- Build settings: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`
- All types are implicitly `@MainActor` unless explicitly marked `nonisolated`
- `@Observable` macro (not `ObservableObject`) — use `@Environment(BookLibrary.self)` in views, `@State private var library = BookLibrary()` in the App entry point
- AVFoundation: `@preconcurrency import AVFoundation`, camera session properties as `nonisolated let`
- File I/O runs in `Task.detached(priority: .userInitiated)`

### Key classes
- **`BookLibrary`** (`Models/BookLibrary.swift`) — `@Observable` in-memory store. Sorted alphabetically by title. Provides `currentlyReading`, `seriesNextUp`, `seriesToPurchase` computed arrays. Maintains `userDefinedSeries: Set<String>` (persisted to `UserDefaults` key `"userDefinedSeries"`) merged into `allSeries` so user-created series without books survive across launches.
- **`MarkdownBookRepository`** (`Services/MarkdownBookRepository.swift`) — implements `BookRepository` protocol. `encode()` and `parse()` are `nonisolated static`. String helpers (`escapeYAML`, `trimYAMLQuotes`, `sanitize`) are `nonisolated private static` methods on the class — NOT String extensions (caused type resolution errors).
- **`BookLookupService`** (`Services/BookLookupService.swift`) — Open Library (`jscmd=data`, no API key) first, Google Books fallback. Both return JSON.
- **`BookSearchService`** (`Services/BookSearchService.swift`) — Hits `openlibrary.org/search.json` with `q=`, `title=`, or `author=` param. Returns `[BookSearchResult]`. `SearchScope` enum: `.all`, `.title`, `.author`.
- **`BarcodeScannerViewModel`** (`Views/Scan/BarcodeScannerViewModel.swift`) — `@MainActor` class, `@StateObject` in `ScanView`. Manages `AVCaptureSession` lifecycle. `startSession()` checks `!s.inputs.isEmpty` to avoid double-configuring on tab switch.

### Series management in `BookLibrary`
- `allSeries` — derived from books + `userDefinedSeries`, sorted
- `addSeries(_ name:)` — adds to `userDefinedSeries` + UserDefaults; no-op if already exists
- `renameSeries(from:to:)` — updates all affected books + `userDefinedSeries`
- `removeSeries(_ name:)` — clears series from all affected books + removes from `userDefinedSeries`

### API data captured
From Open Library: title, authors, description, cover image URL, publish date, source URL.
From Google Books: title, authors, description, thumbnail (http→https forced, `&edge=curl` stripped), publishedDate, previewLink.
Series info is NOT reliably available from either API — entered manually in `BookDetailView`.

**Cover image consistency**: When adding via `AddBookSheet`, the search result's cover URL is always preferred over the ISBN lookup's cover. This ensures the user sees the same cover they chose in search results. The ISBN lookup still provides richer metadata (description, dates, etc.).

### Storage & iCloud sync
- Primary: iCloud Drive container (`FileManager.url(forUbiquityContainerIdentifier: nil)` + `Documents/BookshelfManager/`)
- Fallback: local Documents directory + `BookshelfManager/`
- iCloud capability must be enabled in Xcode (iCloud Documents checked)
- **File coordinator**: All reads in `loadAll()` use `NSFileCoordinator.coordinate(readingItemAt:options:.withoutChanges:)` and all writes/deletes use matching write coordination to prevent corruption during concurrent iCloud sync.
- **Change observer**: `BookLibrary.startICloudObserver()` (called once after first successful `load()`) starts an `NSMetadataQuery` watching `*.md` in `NSMetadataQueryUbiquitousDocumentsScope`. Change notifications trigger a debounced reload (500ms `Task.sleep`, cancelled and restarted on each notification).
- **Self-trigger prevention**: `add()`, `update()`, and `delete()` call `metadataQuery?.disableUpdates()` / `defer { metadataQuery?.enableUpdates() }` so the app's own writes don't cause a spurious reload cycle.

## Views

### `BooksView`
- Custom inline search bar (VStack: text field + segmented picker) — `.searchable()` + `.searchScopes()` do NOT render the scope bar on iOS 26; do not use them
- `SearchField` enum: `.all`, `.title`, `.author`, `.series`
- `SortOrder` enum: `.title` (A–Z), `.dateAdded`, `.seriesOrder` (series A–Z then volume ascending, nil volumes last, no-series books at end)
- `@FocusState` tracks search field focus; keyboard dismissed via `ToolbarItemGroup(placement: .keyboard)` Done button, Return key, or `.scrollDismissesKeyboard(.immediately)` on the list
- Do NOT add `.onTapGesture` to the List to dismiss keyboard — it swallows `NavigationLink` taps
- Author and series labels in each row are tappable `Button`s (`.buttonStyle(.plain)`) — tap author sets search to Author scope, tap series sets search to Series scope
- **Bulk edit**: "Select" button enters selection mode. "All/None" top-left, "Cancel" top-right. Bottom action bar (`safeAreaInset`) with Set Status menu, Set Series menu (+ Add New Series…), Delete button. Confirmation dialog before delete. Exits selection mode after any action. Swipe-to-delete guarded with `guard !isSelecting` to prevent accidental deletes.

### `BookDetailView`
- Tapping a row in Books opens this view
- Editable fields: reading status (Picker with `.pickerStyle(.menu)` — custom label so button shows status color, menu items are system-monochrome), series name (Menu picker from `library.allSeries`), series volume
- Read-only: title, authors, publish date, ISBN, description
- Source URL opens in the user's default browser via `Link`
- Save button in toolbar: shows "Save" → "Saved ✓" (green) for 1.5s. `onDisappear` also saves as a safety net.

### `AddBookSheet`
- `@Binding var query: String`, `@Binding var scope: SearchScope` — state owned by parent (`BooksView`)
- Custom search bar matching `BooksView` pattern
- "Add as" status picker shares `@AppStorage("scanDefaultStatus")` with the Scan tab
- "Series" menu below status picker — defaults to None, persists within session, resets on Done
- After adding: spinner → green checkmark; sheet stays open (no auto-dismiss) so user can add multiple books
- Done button resets `query`, `scope`, and `addSeries` before dismissing

### `BookRowView`
- `onAuthorTap: (() -> Void)?` and `onSeriesTap: (() -> Void)?` — optional callbacks; nil in HomeView (no search bar there), wired in BooksView
- Cover placeholder: title initials on a hashed-color background (articles "a/an/the" skipped). Same palette and logic used in `BookDetailView` and `AddBookSheet`. Do NOT use `book.closed` icon — it clashes with the Unread status badge.
- Shows status badge for ALL statuses (Unread dimmed/secondary, others color-coded)
- Series label shows "SeriesName #N" when volume set, just "SeriesName" when volume is nil

### `BookScanResultView`
- `@Binding var addStatus: ReadingStatus` and `@Binding var addSeries: String?` — both owned by `ScanView`
- Status and series pickers shown only when `!alreadyOwned && onAdd != nil`
- `@Environment(BookLibrary.self)` required for series list and "Add New Series…"
- Series selection persists between scans (state in `ScanView`); resets only when user leaves the tab

### `HomeView`
- Three `List` sections: Reading, Series — Next Up, Series — To Purchase
- All rows are `NavigationLink → BookDetailView`
- `seriesNextUp`: requires ≥1 finished book in series; finds lowest-numbered `.unread` above max finished volume; `.wantToBuy` books intentionally excluded (surface in To Purchase instead)
- `seriesToPurchase`: lowest-numbered `.wantToBuy` per series; no prerequisite on reading progress
- **Data integrity note**: Series grouping is exact-string. Typos create separate groups. Use Settings → Series rename to consolidate.

### `SettingsView`
- Series section: single NavigationLink row showing "N series · N books" summary → `SeriesManagementView`
- Storage and Barcode Lookup: informational stubs only

### `SeriesManagementView`
- Custom search bar at top (filters `allSeries` by `localizedCaseInsensitiveContains`)
- `ContentUnavailableView` for empty library and no-results states
- Tap row to rename (alert); swipe to delete individual series
- **Bulk edit**: same pattern as `BooksView` — "Select"/"All"/"None"/"Cancel", bottom delete bar, confirmation dialog
- **"+" button**: creates a standalone series via `library.addSeries(_:)` — persisted in `userDefinedSeries` so it survives even with no books assigned yet
- Duplicate series silently ignored (no-op in `addSeries`)

## Build & Test Commands

```bash
# Build from command line
xcodebuild -scheme BookshelfManager -sdk iphonesimulator build

# Run tests
xcodebuild test -scheme BookshelfManager -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Known Limitations / Pending Features

- **iCloud download-on-demand** — when a file is in the cloud but not yet downloaded locally, `NSFileCoordinator` will attempt to download it. If the file is not yet available, it may fail silently. `ubiquitousItemDownloadingStatus` check + explicit `startDownloadingUbiquitousItem` not yet implemented.
- **iCloud status in Settings** — availability flag and resolved storage path not yet surfaced in UI.
- **Storage backends** — S3 and Dropbox planned after iCloud is solid. Both would implement the existing `BookRepository` protocol.
- **Barcode Lookup API** — Open Library + Google Books only. Goodreads and similar APIs have discontinued public access. Stub in Settings reserved for future additions.
- **Home tab customization** — user-configurable sections deferred; significant complexity.
- **Series volume during add** — volume is per-book so it stays in `BookDetailView`; series name is now assignable at add time.
- **`.searchScopes()` on iOS 26** — confirmed broken (segmented control never renders). Workaround in place: custom inline search bar in `BooksView` and `SeriesManagementView`. Do not attempt to revert to the native API.
