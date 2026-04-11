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
- **Books** — Searchable, sortable, filterable list of all books. Custom inline search bar (NOT `.searchable()` — that API is broken on iOS 26). Filter/sort menu (top-left toolbar) allows sort by Title A–Z or Date Added, and filter by any reading status. Tap a row to open `BookDetailView`. Swipe to delete.
- **Scan** — Barcode scanner (top ~42% camera, bottom ~58% results). Looks up metadata via Open Library first, Google Books as fallback. Shows a status picker ("Add as") on the result card — selection persists across scans and app restarts via `@AppStorage`. Indicates if the book is already in the collection.
- **Settings** — Series management (rename, delete). Storage and API info stubs.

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
- **`BookLibrary`** (`Models/BookLibrary.swift`) — `@Observable` in-memory store. Sorted alphabetically by title. Provides `currentlyReading`, `seriesNextUp`, `seriesToPurchase` computed arrays.
- **`MarkdownBookRepository`** (`Services/MarkdownBookRepository.swift`) — implements `BookRepository` protocol. `encode()` and `parse()` are `nonisolated static`. String helpers (`escapeYAML`, `trimYAMLQuotes`, `sanitize`) are `nonisolated private static` methods on the class — NOT String extensions (caused type resolution errors).
- **`BookLookupService`** (`Services/BookLookupService.swift`) — Open Library (`jscmd=data`, no API key) first, Google Books fallback. Both return JSON.
- **`BookSearchService`** (`Services/BookSearchService.swift`) — Hits `openlibrary.org/search.json` with `q=`, `title=`, or `author=` param. Returns `[BookSearchResult]`. `SearchScope` enum: `.all`, `.title`, `.author`.
- **`BarcodeScannerViewModel`** (`Views/Scan/BarcodeScannerViewModel.swift`) — `@MainActor` class, `@StateObject` in `ScanView`. Manages `AVCaptureSession` lifecycle. `startSession()` checks `!s.inputs.isEmpty` to avoid double-configuring on tab switch.

### API data captured
From Open Library: title, authors, description, cover image URL, publish date, source URL.
From Google Books: title, authors, description, thumbnail (http→https forced, `&edge=curl` stripped), publishedDate, previewLink.
Series info is NOT reliably available from either API — entered manually in `BookDetailView`.

**Cover image consistency**: When adding via `AddBookSheet`, the search result's cover URL is always preferred over the ISBN lookup's cover. This ensures the user sees the same cover they chose in search results. The ISBN lookup still provides richer metadata (description, dates, etc.).

### Storage
- Primary: iCloud Drive container (`FileManager.url(forUbiquityContainerIdentifier: nil)` + `Documents/BookshelfManager/`)
- Fallback: local Documents directory + `BookshelfManager/`
- iCloud capability must be enabled in Xcode (iCloud Documents checked)

## Views

### `BooksView`
- Custom inline search bar (VStack: text field + segmented picker) — `.searchable()` + `.searchScopes()` do NOT render the scope bar on iOS 26; do not use them
- `SearchField` enum: `.all`, `.title`, `.author`, `.series`
- `@FocusState` tracks search field focus; keyboard dismissed via `ToolbarItemGroup(placement: .keyboard)` Done button, Return key, or `.scrollDismissesKeyboard(.immediately)` on the list
- Do NOT add `.onTapGesture` to the List to dismiss keyboard — it swallows `NavigationLink` taps
- Filter/sort state: `sortOrder` (Title A–Z / Date Added), `statusFilter` (optional `ReadingStatus`)
- `isFiltered` drives the filled/outline variant of the filter toolbar icon
- `addBookQuery` and `addBookScope` are owned here as `@State` and passed as `@Binding` to `AddBookSheet`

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
- After adding: spinner → green checkmark; sheet stays open (no auto-dismiss) so user can add multiple books
- Done button resets `query = ""` and `scope = .all` before dismissing

### `BookRowView`
- Shows status badge for ALL statuses (Unread dimmed/secondary, others color-coded)
- Uses `book.readingStatus.icon` and a local `badgeColor` switch

### `BookScanResultView`
- Receives `@Binding var addStatus: ReadingStatus` — shown as a Picker above the Add button
- Always receives the binding even for the `alreadyOwned` case (picker is hidden)

### `HomeView`
- Three `List` sections: Reading, Series — Next Up, Series — To Purchase
- All rows are `NavigationLink → BookDetailView`
- `seriesNextUp`: requires ≥1 finished book in series; finds lowest-numbered `.unread` above max finished volume; `.wantToBuy` books are intentionally excluded (they surface in To Purchase instead)
- `seriesToPurchase`: groups all series, returns lowest-numbered `.wantToBuy` per series; no prerequisite on reading progress
- **Data integrity note**: Series grouping is exact-string. If a series name is entered with a typo (e.g. "Gamache" vs "Chief Inspector Gamache"), it creates two separate groups. Use Settings → Series rename to consolidate.

### `SettingsView`
- Series section: lists all series with book count, tap to rename (alert), swipe to delete (clears series from all affected books)

## Build & Test Commands

```bash
# Build from command line
xcodebuild -scheme BookshelfManager -sdk iphonesimulator build

# Run tests
xcodebuild test -scheme BookshelfManager -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Known Limitations / Pending Features

- **Series assignment during add** — user must open `BookDetailView` after adding to set series name/volume. Considered adding series picker to `AddBookSheet` and Scan result card (same pattern as the status picker), but deferred pending bulk-edit feature decision.
- **Bulk edit** — no bulk status or series assignment yet. Planned as a future feature; series picker in add flow may be superseded by this.
- **Series auto-detection** — neither API provides a reliable series field; series name/volume entered manually in `BookDetailView`.
- **Settings tab** — storage backend selection, API configuration not yet built.
- **iCloud sync** — capability added, files verified to persist locally; full iCloud sync across devices not yet tested.
- **`.searchScopes()` on iOS 26** — confirmed broken (segmented control never renders). Workaround in place: custom inline search bar. Do not attempt to revert to the native API.
