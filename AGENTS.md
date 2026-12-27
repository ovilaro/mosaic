# AGENTS.md

This file provides guidance for AI agents working on the Mosaic codebase.

## Application Architecture

### Startup Flow
```
Splash
├── Preferences.init()
├── MosaicData.initAppThemePreference(deviceBrightness)
├── MosaicData.init()
│   └── Database.init(onData callback)
└── MosaicData.readItems()
    └── MainNavigationBar (pushReplacement)
```
The `Splash` screen performs a sequential bootstrap: initializes SharedPreferences, resolves the theme, opens the Hive CE database (via `MosaicData.init()`), and finally reads all items into memory before navigating to the main UI.

### Navigation Structure
- **4-tab `NavigationBar`** backed by `LazyIndexedStack` (preserves page state and enables lazy loading).
- **Tabs:** Not Started, In Progress, Finished, Settings.
- **FloatingActionButton** is owned by each `WaterfallItems` tab (not `MainNavigationBar`), so it floats over the waterfall grid only. In two-pane mode it anchors to the left master pane. Tapping it pushes `Search` with the current tab's `targetStatus` so newly added items land in the correct bucket.
- Settings has no FAB.

### Data Flow
```
APIs (IGDB / Open Library)
  → Services (IgdbService / OpenLibraryService)
    → MosaicData ChangeNotifier
      → UI via context.watch<MosaicData>() or Consumer<MosaicData>
```
`Database` and `Preferences` are singletons using the `_internal()` pattern. `IgdbService` and `OpenLibraryService` are regular classes created by `MosaicData`, which accepts optional instances (`MosaicData(igdbService:, openLibraryService:)`) so tests can inject fakes. `MosaicData` is the single source of truth for UI state.

---

## Data Model

### `Item` (Hive CE)
The central domain object. It is polymorphic: an `Item` represents either a **Game** or a **Book**, determined by `itemCategory`. Persisted in the Hive CE box `items` (`lib/services/database.dart`).

| Property | Type | Notes |
|---|---|---|
| `id` | `int` | Hive key. Defaults to `-1` (unsaved); `Database.write` assigns it from `Box.add()` |
| `apiId` | `String` | External API identifier. Collision-avoided by checking `itemCategory` during lookups |
| `itemCategory` | `ItemCategory` | `game` or `book` |
| `itemStatus` | `ItemStatus` | `notStarted`, `inProgress`, `finished` |
| `igdbGame` | `IgdbGame?` | Nested IGDB data |
| `openLibraryBook` | `OpenLibrarySearchDoc?` | Nested Open Library search result |
| `openLibraryWork` | `OpenLibraryWork?` | Loaded lazily via detail request |
| `openLibraryEdition` | `OpenLibraryEdition?` | Loaded lazily via detail request |
| `needsDetailRequest` | `bool` | True for books until work/edition details are fetched |
| `dateTimeCreated` | `DateTime` | Timestamp |
| `dateTimeModified` | `DateTime` | Timestamp |
| `isAdded` | `bool` | **Runtime-only** — excluded via `AdapterSpec<Item>(ignoredFields: {'isAdded'})`. Set after search to indicate DB existence |

### Computed Getters (not persisted)
These re-traverse nested objects on **every access**:
- `name` — Game title or book title/subtitle concatenation
- `shortDesc` — Release year (games) or author + date (books)
- `thumb` — IGDB `thumb_2x` or Open Library `-S.jpg` cover URL
- `coverBig` — IGDB `cover_big_2x` or Open Library `-L.jpg` cover URL
- `summary` — IGDB summary or Open Library description
- `storyInfo` / `itemInfo` — Maps of metadata for the detail screen. `storyInfo` skips excerpts with no text, labels missing comments as `Excerpt`, and appends ` 2`, ` 3`… when the same comment repeats (e.g. `first sentence 2`).

### Static Helper Methods
Static methods on `Item` used by widgets that render the collection and detail screens (located in `lib/models/item.dart`):
- `Item.getCategoryIcon(ItemCategory)` — Returns a `material_symbols_icons` `IconData` for the category ribbon, search tile, and filter chips.
- `Item.getCategoryString(ItemCategory)` — Returns the human-readable category name (`"Games"` / `"Books"`) used in the filter modal.
- `Item.getOrderIcon(ItemOrder, {Color? color})` — Returns a tinted `flutter_svg` `SvgPicture` from `assets/icons/sort-*.svg`, rendered in the `WaterfallItems` app bar leading button.
- `Item.getOrderString(ItemOrder)` — Returns the snackbar text for the current sort order (e.g. `"Sort by date modified descending"`).

### Nested Models Requiring `build_runner`
All persisted types are registered in one place — `lib/hive/hive_adapters.dart` (`@GenerateAdapters([...])`) — which generates the adapters plus `Hive.registerAdapters()` (`lib/hive/hive_registrar.g.dart`). No per-class annotations are needed.
- Root: `Item`, `ItemCategory`, `ItemStatus`
- IGDB: `IgdbGame`, `IgdbCover`, `IgdbGameInfo`, `GameType`
- Open Library search: `OpenLibrarySearchDoc`, `OpenLibraryEditions`, `OpenLibraryEditionsDoc`
- Open Library work: `OpenLibraryWork`, `OpenLibraryAuthor`, `OpenLibraryExcerpt`, `OpenLibraryCreated`, `OpenLibraryType`, `OpenLibraryIdentifiers`, `OpenLibraryLink`
- Open Library edition: `OpenLibraryEdition`, `OpenLibraryEditionType`, `OpenLibraryEditionContributor`, `OpenLibraryEditionClassifications`, `OpenLibraryEditionCreated`

**Never edit generated files by hand** (`.g.dart`, and `hive_adapters.g.yaml`). `hive_adapters.g.yaml` is the Hive schema and **must stay in version control**.

---

## Theme System

`AppStyles` manages a static dual-palette architecture:
- `_lightPalette` / `_darkPalette` hold semantic colors (e.g. `veryDarkGrey` maps to dark text in light mode and light text in dark mode).
- `applyBrightness(Brightness)` mutates the static `_palette` reference at runtime.
- Font: `GoogleFonts.inter()`
- `AppThemePreference` (values: `white`, `black`, `device`) maps to `ThemeMode.light/dark/system`.
- `MainApp` uses `WidgetsBindingObserver` to react to OS-level brightness changes when in `device` mode.

---

## API Integration

### IGDB (Twitch OAuth 2.0)
- **Auth endpoint:** `id.twitch.tv/oauth2/token`
- **Game search:** `api.igdb.com/v4/games` with plaintext `fields` body
- **Auth token:** Validated via `IgdbAuthResult.isTokenValid` which compares `issued + expiresIn` against `DateTime.timestamp()`.
- **Rate limiting:** 250ms enforced in `IgdbService` between requests.

### Open Library
- **Search:** `openlibrary.org/search.json`
- **Work details:** `openlibrary.org/works/$olid.json`
- **Edition details:** `openlibrary.org/books/$olid.json`
- **Required header:** `User-Agent` (loaded from `.env`)
- **Rate limiting:** 250ms enforced in `OpenLibraryService` by **waiting** (`_waitForRateLimit()`), not by dropping requests. The previous "return null if too soon" behaviour silently skipped the edition request when it followed the work request immediately.
- **`fields` param:** a **Search API-only** feature. `/works/$olid.json` and `/books/$olid.json` ignore it and return the full record (verified 2026-11-11 with curl). Detail requests therefore send no `fields` param — sending a partial list is a latent trap if Open Library ever starts honouring it.
- **Edition `contributions`:** `/books` returns `contributions` as a `List<String>` (e.g. `"Tony Ross (Illustrator)"`). This is **not** the same key as `contributors` (objects with `role`/`name`), which the older model reads and which Open Library effectively does not populate. `OpenLibraryEdition.contributions` (index 25) holds the former and is rendered as `"Contributors"` in `Item.itemInfo`.

### Image URL Construction
- **IGDB Covers:** Raw URL is protocol-relative (`//...`). Prefixed with `https:` and `thumb` is replaced by `thumb_2x` (list) or `cover_big_2x` (detail).
- **Open Library Covers:** Constructed from the OLID, using `/b/olid/{olid}-S.jpg` (thumb) or `-L.jpg` (detail) with `?default=false`.

### HTTP request collection (`hurl/`)

The API requests live in `hurl/` as plain-text [hurl](https://hurl.dev) files, which replaced the earlier Bruno collection. Each file mirrors a service method; `hurl/README.md` holds the file→method table, the API notes and troubleshooting.

- **No credentials in the repo:** values are injected from the gitignored `.env`, which the app also reads. `hurl/00-preflight.hurl` fails fast when `.env` is missing or incomplete.
- **Run one request (from the repo root):** `hurl --secrets-file .env hurl/igdb/games.hurl`
- **Smoke-test all:** `hurl --test --secrets-file .env hurl/`
- Use `--secrets-file` rather than `--variables-file`: it redacts the values from `--verbose` output and reports.
- Pending or unverified work is tracked in `TODO.md`.

---

## Widget Catalog

| Widget | File | Purpose |
|---|---|---|
| `LazyIndexedStack` | `lib/widgets/lazy_indexed_stack.dart` | Lazy-loaded `IndexedStack`. **Children MUST be const** for correct caching. Built index is preserved across rebuilds. |
| `WaterfallItem` | `lib/widgets/waterfall_item.dart` | Grid card with `Hero` image transition, category ribbon, bottom name overlay. Uses `memCacheWidth` on `CachedNetworkImage`. Accepts `onTap` (injected by parent), `useHero` (false in two-pane mode to avoid duplicate-tag assertions), and `isSelected` (blue border on the selected card). |
| `SearchTile` | `lib/widgets/search_tile.dart` | List tile with thumbnail, title, category icon, short description, and add/delete toggle. |
| `FiltersCategory` | `lib/widgets/filters_category.dart` | Selectable Card chip for enabling/disabling a category in filters. |
| `ItemCategoryRibbon` | `lib/widgets/item_category_ribbon.dart` | Small rounded badge in the top-right of cover images showing the category icon. |
| `ItemInfoTable` | `lib/widgets/item_info_table.dart` | `Table` widget that renders `Map<String, String>` metadata rows. |

---

## Search Implementation

1. **Debounced Input:** `Search` stateful widget waits 750ms of idle typing before calling `MosaicData.search()`.
2. **Sequential API Calls:** IGDB and Open Library are queried sequentially (not concurrently) based on filter toggles. IGDB search completes before Open Library search begins.
3. **Interleaving:** Results from both APIs are interleaved (game, book, game, book...) up to the max length of the two result sets.
4. **Added Check (N+1):** After building the result list, each item individually calls `Database.instance.isApiIdAdded()`. **Known issue:** This is an N+1 query.
5. **Filter Modal:** A `showModalBottomSheet` with `isScrollControlled: true` allows toggling which categories participate in search.
6. **Network Resilience:** `IgdbService` / `OpenLibraryService` requests use a 10s timeout and catch `TimeoutException` / `ClientException` / `SocketException`, returning empty results instead of throwing. `MosaicData.search()` trims input, keeps partial results, and exposes `searchError`, which `Search` renders as an inline notice.

### Known gaps / TODO (2026-09-19)

> **Search needs significant work — treat as an active workstream.**

**Correctness / robustness**
- **Query escaping:** the IGDB body interpolates the raw term (`search "$str";` in `IgdbService.search`). A `"` in the term breaks the query — escape/validate input.
- **In-flight race:** no cancellation or request-version guard, so a slow earlier search can overwrite a newer one's results.
- **Pagination:** IGDB is hardcoded to `limit 100`; Open Library uses the API default. Neither paginates.
- **Remaining error handling:** search is covered, but other async paths still lack guards (see Error Handling Standards).

**Performance**
- **N+1:** `isApiIdAdded()` is called per result (`mosaic_data.dart`); batch it into one query.
- **Sequential sources:** IGDB and Open Library run sequentially; run them concurrently and interleave afterward.
- **`ListView` with an explicit `for`:** `search.dart` materializes every row instead of using `ListView.builder`.
- **Full rebuild:** every search step calls `notifyListeners()`; scope rebuilds with `Selector`.

**UX**
- Fixed 750 ms debounce with no per-source loading indication, no retry, no recent-search history, and no empty/zero-result state.
- `Search` has no wide/two-pane layout (see Widescreen open questions).

---

## Item Detail Screen

- **Entry Parameters:** Receives `itemId` (int) and `embedded` (bool, default `false`). Fetches the live `Item` via `MosaicData.getItem(id)`.
- **Two modes:**
  - **Pushed route (`embedded: false`):** full-screen `Scaffold` pushed from grid tap; keeps `Hero(tag: item.id)` on the cover for the grid→detail transition.
  - **Embedded (`embedded: true`):** rendered inside the right pane of two-pane `WaterfallItems`; no `Hero` (would collide with the grid's `Hero` on the same screen). Delete closes the dialog without popping the nav stack — the parent `WaterfallItems` invalidates its `_selectedItemId` when the item leaves the bucket.
- **Lazy Detail Loading:** If `needsDetailRequest == true`, it triggers `updateDetailInfoIfNeeded()` and displays a `RefreshProgressIndicator`.
- **Split body (embedded only, detail pane width ≥ 700):** shared single scroll, no vertical divider:
  - Row 1 — summary + shortDesc (left, flex 6) | cover (right, flex 4).
  - Centered full-width — `SegmentedButton` + "Only update" row.
  - Row 2 — `storyInfo` (left) | `itemInfo` table (right), equal 50/50.
  - Bottom — centered delete button.
  - Item name is **not** rendered in the body (AppBar shows it). Narrow embedded panes (< 700) and pushed routes fall back to the single centered column with name below the cover.
- **Status Toggle:** `SegmentedButton<ItemStatus>` allows immediate state changes.
- **Only Update Button:** A secondary action (`"Only update"`) calls `updateItemModifiedDate(item)`, which refreshes `dateTimeModified` to now without changing the status — useful for bumping an item to the top of a modified-date sort without altering its progress.
- **Share:** Downloads cover image bytes via `http.get()`, constructs an `XFile`, and shares via `SharePlus.instance.share()` along with summary text.
- **Delete:** Requires a confirmation `AlertDialog` via `deleteItemApiId()`.

---

## Widescreen / Two-Pane Mode (WIP — Iterating)

> **Status:** Work in progress. Behavior and breakpoints may change in future iterations.

`WaterfallItems` is adaptive: at window widths ≥ 900 (`_twoPaneBreakpoint`) it renders a two-pane layout; below that it falls back to the single full-width grid with pushed detail routes.

### Layout
- **Master pane** (`SizedBox(width: 380)`): its own `Scaffold` with the waterfall `AppBar` (title + sort + filter) and the `WaterfallFlow` grid. The FAB anchors here (bottom-right of the master pane), not at the `MainNavigationBar` level.
- **VerticalDivider** between panes (width: 1).
- **Detail pane** (`Expanded`): renders `ItemDetail(embedded: true)`, which has its own `Scaffold`/`AppBar` showing the item name.

### Selection State
- `_selectedItemId` lives in `_WaterfallItemsState` (per-tab; preserved by `LazyIndexedStack`). Not in `MosaicData`.
- Tapping a grid card sets the selection (no `Navigator.push` in two-pane mode).
- **Build-time invalidation:** if the selected item is no longer in `getItemsWithStatus(status)` (deleted, or status moved it to another bucket), `_selectedItemId` is cleared to `null` during the `Consumer` builder. No `setState`/pop needed.
- When no item is selected, the detail pane shows a "Select an item" placeholder `Scaffold`.

### `WaterfallItem` contract in two-pane mode
- `useHero: false` — avoids duplicate `Hero(tag: item.id)` on the same screen (grid + embedded detail would otherwise assert).
- `isSelected: _selectedItemId == item.id` — renders a blue border around the selected card.
- `onTap` is injected (wide → `setState`, narrow → `Navigator.push`).

### macOS window
- Default window size is 390×844 (`macos/Runner/MainFlutterWindow.swift`), a phone-like portrait viewport for quick UI testing; resize past 900px to exercise two-pane.
- **Entitlements:** `com.apple.security.network.client` added to both `DebugProfile.entitlements` and `Release.entitlements` — required for outgoing HTTP (IGDB / Open Library / CachedNetworkImage) under the App Sandbox.

### Open questions for future iteration
- Breakpoint values (outer 900, inner 700) and master pane width (380) may need tuning.
- Whether `Search` and `Settings` should gain their own wide layouts.
- `Consumer<MosaicData>` still wraps the whole `WaterfallItems` `Scaffold` (perf regression flagged below).

---

## Error Handling Standards

**Current gaps:**
- Most async operations in `MosaicData` (especially `updateDetailInfoIfNeeded`) lack try-catch blocks.
- `ItemDetail` share feature does not guard against failed cover image downloads.
- Services log errors via `debugPrint` but do not propagate user-facing feedback.

**Guidelines:**
1. Wrap all service-bound async calls in try-catch.
2. Log via `debugPrint` or a logger, then handle gracefully (return empty/.null, show SnackBar, or expose an error state).
3. Do not use `!` operator on API results without null checks.
4. Consider introducing a `MosaicData.errorMessage` field or using `ScaffoldMessenger` for critical failures.

---

## Critical Issues to Address

### Bugs (Verified 2026-11-11)
- **Missing error handling (partial)** - Search calls (2026-09-19) and `updateDetailInfoIfNeeded()` (2026-11-11) are now guarded. Remaining async paths still lack try-catch: `addOrUpdateItem`/`deleteItemApiId` callers, the `ItemDetail` share flow, and `MosaicData.init()`/`readItems()`.
- **Detail retry** - `updateDetailInfoIfNeeded()` makes a single attempt per item: it always clears `needsDetailRequest` (even on failure) because `ItemDetail` calls it from `build()`, so keeping the flag set would retry on every rebuild. A real network failure therefore leaves the book without work/edition details until manually re-added. No retry UI yet.
- **IGDB rate limiter** - `IgdbService.search()` still drops requests made less than 250ms apart (returns an empty list) instead of waiting; same pattern that was fixed in `OpenLibraryService`.

### Code Quality (Unfixed)
- **N+1 query problem** in search (`lib/provider/mosaic_data.dart:96`) - Loops through results calling `isApiIdAdded()` individually instead of batching

---

## Testing

Tests exist for the database, the Open Library service, and `MosaicData` (added 2026-11-11). Widget tests and integration tests are still missing.

### Test Framework
- Flutter's built-in `flutter_test` package.
- Location: `test/` mirroring `lib/` structure.
- Fixtures: `test/fixtures/` holds real Open Library JSON payloads.

### Existing Tests
| File | Covers |
|---|---|
| `test/services/database_test.dart` | Hive write/get/delete round-trip, key stamping, per-category delete, `dispose()` → `init()` after adapter registration, idempotent `dispose()`. |
| `test/services/open_library_service_test.dart` | `/books` URL + `contributions` parsing, sequential work → edition throttling (waits instead of dropping), `fields`-free detail URLs, network failures returning `null`, `User-Agent` header. |
| `test/provider/mosaic_data_test.dart` | `isFilteringActive` per `FilterRange`, `getItemsWithStatus` filtering/sorting, `updateDetailInfoIfNeeded` (work + edition fetched, flag cleared, item persisted). |

### Mocking Strategy
- **HTTP:** `MockClient` from `package:http/testing.dart`, injected via `OpenLibraryService(httpClient: ...)`.
- **dotenv:** `dotenv.loadFromString(envString: 'OPEN_LIBRARY_USER_AGENT=...')` in `setUpAll` (detail tests do not need the IGDB keys).
- **SharedPreferences:** `SharedPreferences.setMockInitialValues({})` then `await Preferences.instance.init()`.
- **Hive CE:** call `Database.instance.init(watcher, hivePath: tempDir.path)` — the `hivePath` parameter uses `Hive.init(path)` instead of `Hive.initFlutter()`, so tests do not need `path_provider`. `Database` is a singleton: `dispose()` it in `setUp`/`tearDown`. Adapters can only be registered **once per isolate**; `init()` guards with `Hive.isAdapterRegistered(0)`.
- **Services in `MosaicData`:** inject fakes via `MosaicData(igdbService: ..., openLibraryService: ...)`. `OpenLibraryService` methods can also be overridden in a subclass.
- **Provider Tests:** Use `ChangeNotifierProvider` with `tester.pumpWidget()` to verify `MosaicData` notifies listeners.

### Priority Areas (not yet covered)
- **`LazyIndexedStack`** - Verify lazy build (only visible index built), cache persistence, and length-change adaptation.
- **`IgdbAuthResult`** - Token validity boundary checks (expired vs. valid).
- **`Item` computed getters** - `name`, `coverBig`, `thumb` with both game and book payloads.
- **`Preferences`** - Round-trip serialization/deserialization for enums (`ItemOrder`, `AppThemePreference`).
- **Widget tests for `WaterfallItem` and `SearchTile`** - Null cover handling, add/delete button states.

### Commands
```bash
flutter test                       # Run all tests
flutter test test/services         # Run service tests only
flutter test test/provider         # Run provider tests only
```

---

## Development Guidelines

### Git Workflow
- **Never run `git add`, `git commit`, `git push`, or any other history-mutating git command** unless the user explicitly asks for it in the current request.
- Leave all changes in the working tree for the user to review and commit themselves.
- When asked, provide a suggested commit subject only — do not create the commit.

### Before Making Changes
1. Check existing patterns in similar files.
2. Follow the singleton pattern for services (`_internal()`).
3. Add new persisted types to `lib/hive/hive_adapters.dart` and regenerate; computed getters are not persisted automatically.
4. Never edit `.g.dart` files manually.

### State Management
- All state flows through `MosaicData` provider.
- Use `context.watch()` for rebuilds, `context.read()` for single calls.
- **Performance tip:** `Consumer<MosaicData>` wrapping a `Scaffold` rebuilds the entire subtree. Prefer `Selector` to scope rebuilds to specific slices (e.g. only the items list).

### Data Layer
- Hive CE requires `build_runner` regeneration after model changes (`lib/hive/hive_adapters.dart`).
- `Database.init(watcher, {hivePath})` opens the `items` box; `hivePath` is for tests (uses `Hive.init` instead of `Hive.initFlutter`). `Database.dispose()` is idempotent and safe before `init()`; `init()` guards adapter registration, so `dispose()` → `init()` works.
- Preferences uses `SharedPreferences` singleton.

### Database Inspection (debug only)
- **Hive CE inspector** - `hive_ce` includes a DevTools extension (since 2.13.0). Run `flutter run`, open the DevTools URL and use the `hive_ce` tab. Boxes opened through `Hive.openBox` register automatically; the extension reads `lib/hive/hive_adapters.g.yaml` for field names. It is read-only. Nested objects are reached by clicking the `{...}` cells (a breadcrumb stack opens); horizontal scroll needs shift+wheel or a trackpad swipe (there is no visible scrollbar).
- `flutter_db_inspector` + `flutter_db_inspector_hive` were evaluated (2026-11-11) and **removed**: its key-value view is a flat `key`/`value`/`type` grid and the value panel shows JSON as text, so it does not replace the built-in drill-down. Do not re-add without a concrete need.

### Common Commands
```bash
flutter pub get                     # Install dependencies
flutter run                         # Run app
flutter test                        # Run tests
dart run build_runner build         # Regenerate Hive CE adapters
dart run build_runner watch         # Auto-regenerate on changes
hurl --secrets-file .env hurl/igdb/games.hurl   # Run one API request (see hurl/README.md)
hurl --test --secrets-file .env hurl/           # Smoke-test every API request
flutter build apk --release          # Signed release APK (needs android/key.properties)
ASC_KEY_ID=... ASC_ISSUER_ID=... ./scripts/upload-testflight.sh  # Build, validate, upload iOS to TestFlight
```
> build_runner 2.17 dropped `--delete-conflicting-outputs` (it is ignored with a warning); the plain command is correct.

---

## File Locations

- **State:** `lib/provider/mosaic_data.dart`
- **Models:** `lib/models/` (Item, IgdbGame, OpenLibrary, AppThemePreference, IgdbAuthResult)
- **Hive CE adapters:** `lib/hive/hive_adapters.dart` (generated `hive_adapters.g.dart` / `hive_adapters.g.yaml` / `hive_registrar.g.dart`)
- **Services:** `lib/services/` (Database, Preferences, IgdbService, OpenLibraryService)
- **Screens:** `lib/screens/` (Splash, MainNavigationBar, WaterfallItems, Search, Filters, ItemDetail, Settings)
- **Styles:** `lib/styles/app_styles.dart`
- **Widgets:** `lib/widgets/` (LazyIndexedStack, WaterfallItem, SearchTile, FiltersCategory, ItemCategoryRibbon, ItemInfoTable)
- **API Keys:** `lib/api_keys.dart` (loads from `.env` file)

### Enums

| Enum | Location | Values | Purpose |
|---|---|---|---|
| `ItemCategory` | `lib/models/item.dart` | `game`, `book` | Polymorphic discriminator for `Item` (game vs book). |
| `ItemStatus` | `lib/models/item.dart` | `notStarted`, `inProgress`, `finished` | Progress bucket shown on the 3 waterfall tabs and detail screen segmented button. |
| `ItemOrder` | `lib/models/item.dart` | `addedAsc`, `addedDesc`, `modifiedAsc`, `modifiedDesc` | Sort order for waterfall grids, cycled by the app bar leading button. |
| `AppThemePreference` | `lib/models/app_theme_preference.dart` | `white`, `black`, `device` | Persisted theme choice; resolves to `ThemeMode.light/dark/system` and to a `Brightness` for `AppStyles.applyBrightness`. |
| `FilterRange` | `lib/screens/filters.dart` | `list`, `search` | Distinguishes "list view" filters from "search filters" — stored under separate SharedPreferences keys and rendered in different filter modals. |
| `MainAppBarType` | `lib/screens/main_navigation_bar.dart` | `notStarted`, `inProgress`, `finished`, `settings` | Identifies which tab `WaterfallItems` is rendering (also used to map to `ItemStatus` and to gate the FAB). |

### SharedPreferences Keys (`lib/services/preferences.dart`)

| Key | Type | Default |
|---|---|---|
| `${ItemCategory}` (e.g. `ItemCategory.game`) | `bool` | `true` — whether the category is enabled for the list view |
| `${ItemCategory}/${FilterRange}` (e.g. `ItemCategory.game/FilterRange.list`) | `bool` | `true` — per-category / per-filter-range toggle |
| `ItemOrder` | `String` (enum name) | `ItemOrder.addedAsc` |
| `AppThemePreference` | `String` (`"white"` / `"black"` / `"device"`) | `"device"` |
| `NavBarLabelsEnabled` | `bool` | `false` |

---

## Asset & Build Configuration

### Assets
```yaml
assets:
  - .env                         # API keys & secrets
  - assets/placeholders/         # Fallback cover/thumb images
  - assets/icons/                # SVG sort icons used by Item.getOrderIcon()
  - assets/app_icon/             # Launcher icon sources
```

### Packages used for build tooling
- `flutter_launcher_icons` — Generates platform app icons.
- `package_rename` — Configures Android/iOS bundle identifiers:
  - Android: `app.ovilaro.flutter_mosaic`
  - iOS: `app.ovilaro.flutter-mosaic`

---

## Scroll Performance

- ✅ **`memCacheWidth` added to CachedNetworkImage** (`lib/widgets/waterfall_item.dart:38`) — Reduces memory and decode time by downscaling images to display width.
- ✅ **`collectGarbage` removed** (`lib/screens/waterfall_items.dart:84-99`) — Image eviction on scroll-out removed; Flutter's image cache handles memory pressure with LRU eviction.
- ✅ **`lastChildLayoutTypeBuilder` removed** (`lib/screens/waterfall_items.dart:84-86`) — Dead code removed (condition was always false).

### Outstanding Performance Issues
- **`getItemsWithStatus()` runs on every rebuild** (`lib/provider/mosaic_data.dart:104-134`) — Every `notifyListeners()` causes full `.where().toList()` + `.sort()`. Cache the result and invalidate only when items/order/filters change, using a dirty flag or `Selector`.
- **`Consumer<MosaicData>` wraps entire Scaffold** (`lib/screens/waterfall_items.dart:23`) — Any MosaicData change (theme, nav labels, etc.) rebuilds entire Scaffold + grid. Use `Selector` to scope rebuilds to just the items list and filter/sort state, or move `Consumer` down to just the `body`.
- **Computed `@ignore` getters re-traverse nested objects** (`lib/models/item.dart:106-231`) — `name`, `coverBig`, `thumb`, `shortDesc` re-traverse and recompute on every access. Cache these as `late` fields or compute once at insertion time.
- **`search.dart` uses `ListView` with explicit `for` loop** instead of `ListView.builder`, materializing all widgets regardless of viewport.
- **`main.dart` watches `MosaicData`** — Theme changes rebuild the entire `MaterialApp` tree, which is acceptable but should be noted if the app grows.

---

## Known Anti-patterns to Avoid

1. Don't hardcode credentials - use `.env` file with validation (see `_validateApiKeys()` in `main.dart`).
2. Don't use `!` operator without null checks.
3. Don't create new service instances (use singleton pattern).
4. Don't duplicate filter modal code - extract to reusable method.
5. Don't ignore async errors - always add try-catch.
6. **New:** Don't mutate items inline in async detail loaders without transaction safety (see `updateDetailInfoIfNeeded`).
7. **New:** Avoid `Consumer<EntireProvider>` at high levels of the widget tree; prefer `Selector` for granular rebuilds.
8. **New:** Don't call `setState` multiple times in a tight synchronous block (e.g., `Splash.init`) when a single call at the end would suffice.

---

## Code Review Recommendations

### Current Changes Review
- **LazyIndexedStack const requirement** - Children MUST be const widgets for proper caching (documented in class dartdoc).

### Verified Changes (2026-11-11) — commit `c206820`

> Verified on 2026-11-11: `flutter analyze` clean, **19 tests pass** (`flutter test`), and `flutter build macos --debug` succeeds. The book detail flow (search → add → open detail → excerpts visible) was confirmed manually; app quit and hot restart were not re-tested.

- **Open Library edition endpoint** - `/books/$olid.json` confirmed: returns 200 and parses with `OpenLibraryEdition.fromJson` (publishers, pages, ISBN). The previous `/works/` URL was wrong.
- **Detail `fields` params removed** - `getWorkDetails()`/`getEditionDetails()` no longer send `fields`. Both detail endpoints ignore it (verified with curl on 2026-11-11), so it had no filtering effect and would silently drop fields if ever honoured. The `exerpts` → `excerpts` fix is retained but is inert for the same reason.
- **Edition contributions** - `/books` returns `contributions` (`List<String>`), not `contributors`. Added `OpenLibraryEdition.contributions` (Hive index 25; adapter regenerated, old records still readable because the adapter stores a field count) and render it as `"Contributors"` in `Item.itemInfo`.
- **Edition request no longer dropped** - `OpenLibraryService` now waits for the 250ms interval (`_waitForRateLimit()`) instead of returning `null`. Previously the edition call that follows the work call was frequently discarded.
- **Hive subscription + re-init** - `Database.dispose()` cancels the watch subscription and closes the box; `init()` guards `Hive.registerAdapters()` with `Hive.isAdapterRegistered(0)`, so `dispose()` → `init()` no longer throws. `init()` accepts `hivePath` so tests bypass `path_provider`.
- **Detail loading** - `updateDetailInfoIfNeeded()` is wrapped in try-catch, guards null work/edition keys, and no longer fires a redundant `notifyListeners()` after `addOrUpdateItem()`.
- **Filter helper rename** - `isAnyFilterEnabled()` → `isFilteringActive()`; both call sites updated. The old "inverted filter logic" bug was a false positive — the logic matches the UI intent (filter icon highlights only while filtering).
- **Dependency bump** - `google_fonts` `^8.2.1` → `^9.0.0` resolves and builds with Flutter 3.47; no app code changes were required. `pubspec.yaml` declared `sdk: ^3.13.0`, matching the lockfile's Dart ≥3.13 / Flutter ≥3.47 floor. *(Since superseded: `^3.14.0` on Dart 3.14.0.)*

### Resolved Issues
- ✅ **LazyIndexedStack documentation** - Added comprehensive class and member documentation with prominent const requirement warning.
- ✅ **LazyIndexedStack optimization** - Removed child change detection logic (relies on const children as documented).
- ✅ **LazyIndexedStack robustness** - Removed redundant bounds checks (guaranteed by assertions).
- ✅ **Navigation accessibility** - Added `tooltip` properties for screen reader support.
- ✅ **Navigation labels** - Labels use proper strings (`'Not Started'`, `'In Progress'`, etc.) with `tooltip`, not empty strings.
- ✅ **Nav bar height** - Extracted to `AppStyles.navBarCompactHeight` (`app_styles.dart:222`) instead of magic number.

### Widescreen / Two-Pane Mode (2026-07-06) — WIP
- ✅ **macOS network entitlement** - Added `com.apple.security.network.client` to `DebugProfile.entitlements` and `Release.entitlements` (required for outgoing HTTP under the App Sandbox).
- ✅ **macOS default window size** - 390×844 (`macos/Runner/MainFlutterWindow.swift`) for a phone-like portrait viewport; resizable for two-pane.
- ✅ **Two-pane adaptive layout** - `WaterfallItems` is now a `StatefulWidget` with per-tab `_selectedItemId`. At width ≥ 900 it renders master (grid, 380px) + detail (`ItemDetail` embedded) panes. Below 900, the single full-width grid + pushed detail route is unchanged.
- ✅ **`WaterfallItem` parameterized** - Now accepts `onTap`, `useHero`, `isSelected`. Hero disabled in two-pane mode (avoids duplicate `Hero(tag: item.id)` assertions); selected card renders a blue border.
- ✅ **`ItemDetail` embedded mode** - New `embedded` flag. When true: no `Hero` on cover; delete closes the dialog without popping the nav stack; body splits into two columns (summary+shortDesc left / cover right, centered buttons, storyInfo left / itemInfo table right, centered delete) when the detail pane width ≥ 700; name hidden from body (AppBar shows it).
- ✅ **FAB moved to `WaterfallItems`** - Removed from `MainNavigationBar`. Each waterfall tab owns its FAB; it floats over the grid in narrow mode and over the master pane in two-pane mode. Settings has no FAB.

### Modernization (2026-06-28)
- ✅ **Android toolchain upgraded** - Gradle 8.12→8.14, AGP 8.9.1→8.12.1, Kotlin 2.1.0→2.2.20, Java 11→17.
- ✅ **Migrated to Flutter Built-in Kotlin** - Removed `id("kotlin-android")` plugin; added top-level `kotlin { compilerOptions { jvmTarget = JvmTarget.JVM_17 } }` DSL; set `builtInKotlin=true` and `newDsl=true` in `gradle.properties`. *(Superseded 2026-09-19 — the Flutter 3.47.5 template defaults `builtInKotlin=false`/`newDsl=false` are used again; see SDK & Android Toolchain below.)*
- ✅ **share_plus upgraded to 13.2.0** - Built-in Kotlin compatible; no longer applies KGP. `SharePlus.instance.share(ShareParams(...))` API is already in use in `lib/screens/item_detail.dart:50`.
- ✅ **Dependency upgrades** - `google_fonts` 6.3.2→8.1.0, `flutter_dotenv` 5.0.2→6.0.1, `flutter_lints` 5.0.0→6.0.0, `isar_community` (+ `_flutter_libs` + `_generator`) 3.3.0→3.3.2.
- ✅ **Added `build_runner` to `dev_dependencies`** - Was previously missing; `dart run build_runner build` now actually works for regenerating Isar schemas.
- ✅ **iOS platform pinned to 13.0** - Uncommented `platform :ios, '13.0'` in `ios/Podfile`. Required by `share_plus 13+`. *(Superseded 2026-09-20 — deployment target bumped to 15.0 and SPM enabled; see iOS: SPM & UIScene Migration below.)*
- ✅ **Dart SDK constraint** - Was `^3.13.0` (lock recorded `dart: ">=3.13.0 <4.0.0"`). Bumped from `^3.12.0` on 2026-11-11 to match the resolved deps (`google_fonts 9` requires Dart ≥3.13). *(Superseded 2026-11-22 — now `^3.14.0`; see the Flutter 3.50.1 upgrade below.)*
- ✅ **Lint fixes for `flutter_lints 6.0.0`** - Added `Future<void>` return types to 3 async methods in `MosaicData` (`init`, `addOrUpdateItem`, `deleteItemApiId`) — newly flagged by `strict_top_level_inference`.
- ✅ **Isar schema regenerated** - `item.g.dart` schema version string bumped from `'3.3.0'` to `'3.3.2'`. Other `.g.dart` files were rewritten identically (no `version` string in those schemas).

### Flutter 3.50.4 & Release 0.1.0 (2026-12-25)

- ✅ **Flutter 3.50.4 / Dart 3.14.4** - `flutter pub upgrade` within existing constraints; direct lower bounds bumped to `cached_network_image ^4.1.2`, `flutter_svg ^2.5.1`, `http ^1.7.0`, `hive_ce ^2.26.5`, `hive_ce_flutter ^2.6.3`, `path_provider ^2.1.7`, `provider ^6.1.6`, `material_ui ^1.14.0`, `build_runner ^2.17.2`, `hive_ce_generator ^1.13.1`. `flutter analyze` clean, 19 tests pass. Android toolchain already matched the 3.50.4 template (Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20); iOS 15.0 / macOS 12.0 unchanged.
- ✅ **Bundle IDs, team and version** - Version `0.1.0+1`; iOS bundle `app.ovilaro.flutter-mosaic`, Android applicationId/namespace `app.ovilaro.flutter_mosaic` (Android package names cannot contain hyphens), `DEVELOPMENT_TEAM = LQ7S2HXRWD` (automatic signing), `ITSAppUsesNonExemptEncryption = false`. `package_rename_config` updated to match.
- ✅ **Android release signing** - `android/app/build.gradle.kts` loads gitignored `android/key.properties` and signs release builds with `android/app/upload-keystore.jks` (alias `mosaic`). Missing `key.properties` fails a release build instead of silently using the debug key.
- ✅ **Release INTERNET permission** - `android/app/src/main/AndroidManifest.xml` now declares `android.permission.INTERNET`; debug/profile manifests had it from the Flutter tool, so release APKs previously could not reach IGDB or Open Library.
- ✅ **Android release** - Signed APK (55.8 MB, package `app.ovilaro.flutter_mosaic`, version 0.1.0 / 1) attached to GitHub Release `v0.1.0` as `mosaic-0.1.0-build1.apk` with a `.sha256` file. Tag `v0.1.0` points at `de7bed9` (later site commits are not in the release tag).
- ✅ **iOS TestFlight** - Archive/IPA signed with Apple Distribution for team `LQ7S2HXRWD`; uploaded build 1 (delivery UUID `98e92250-6e22-4a02-91c9-d985e4329ae7`). **Public TestFlight beta review passed** — join at <https://testflight.apple.com/join/nk2hHvk3>.
- ✅ **Upload automation** - `scripts/upload-testflight.sh` validates and uploads the IPA via `xcrun altool` with an App Store Connect API key (`ASC_KEY_ID`, `ASC_ISSUER_ID`, key at `~/.appstoreconnect/private_keys/AuthKey_<KEY_ID>.p8`); `BUILD_NUMBER` overrides the pubspec build number.
- ✅ **Website & privacy** - GitHub Pages landing page and privacy policy live at <https://ovilaro.github.io/mosaic/> and <https://ovilaro.github.io/mosaic/privacy/>; privacy URL set in App Store Connect App Privacy and TestFlight Test Information; repo homepage set.
- ⚠️ **Deferred for portfolio beta** - IGDB client ID/secret are still bundled via the `.env` asset in public APKs/IPAs; move IGDB auth behind a proxy before a public App Store release (see `TODO.md`). No in-app privacy link yet.

### Flutter 3.50.1 Upgrade (2026-11-22)

Upgraded from Flutter 3.47.6 to **3.50.1** (Dart 3.14.0). Verified: `flutter analyze` clean, **19 tests pass**, `dart run build_runner build` regenerates byte-identical Hive adapters, and both `flutter build macos --debug` and `flutter build apk --debug` succeed.

- ✅ **Dart SDK constraint `^3.13.0` → `^3.14.0`** - `pubspec.yaml` `environment.sdk` now matches the installed SDK (lockfile records `dart: ">=3.14.0 <4.0.0"`).
- ✅ **Dependency constraints tightened to the resolved versions** - `flutter pub outdated` reported every direct dependency already at its latest major, so no package *version* changed. Only the lower bounds moved: `cached_network_image ^4.0.7`, `flutter_svg ^2.5.0`, `hive_ce ^2.24.0`, `hive_ce_flutter ^2.6.0`, `path_provider ^2.1.6`, `share_plus ^13.3.1`, `shared_preferences ^2.5.6`, `flutter_dotenv ^6.0.2`, `path ^1.9.1`, `hive_ce_generator ^1.12.1`, `build_runner ^2.17.1`. Already current: `google_fonts 9.0.0`, `http 1.6.0`, `material_symbols_icons 4.2960.0`, `provider 6.1.5+1`, `waterfall_flow 3.1.1`, `flutter_lints 6.0.0`, `flutter_launcher_icons 0.14.4`, `package_rename 1.10.1`.
- ✅ **`material_ui` is a pinned direct dependency** - Was `material_ui: any`; now `^1.11.1` (the version resolved for 3.50.1). It is first-class now because every file in `lib/` imports it (see the import migration below).
- ✅ **`flutter/material.dart` → `material_ui/material_ui.dart` migration complete** - All **20** files under `lib/` import `package:material_ui/material_ui.dart`; **zero** files import `package:flutter/material.dart` or `package:flutter/cupertino.dart`. This is the migration that Flutter's Material/Cupertino decoupling required and that was previously deferred under "CachedNetworkImage 4.0.0" below.
  > **Rule: never mix `package:flutter/material.dart` with `package:material_ui/material_ui.dart` in this project.** The two expose distinct types (`Widget`, `ThemeData`, …) that do not unify, so a stray import produces confusing type errors rather than a missing-import warning.
- ✅ **Android toolchain aligned with the Flutter 3.50.x template** - Gradle 9.3.1→**9.5.0**, AGP 9.1.0→**9.3.1**, Kotlin 2.4.0→**2.4.20** (`android/gradle/wrapper/gradle-wrapper.properties`, `android/settings.gradle.kts`). A fresh `flutter create` on 3.50.1 ships exactly these versions; no `flutter config --jdk-dir` workaround was needed. `gradle.properties` and `app/build.gradle.kts` needed no changes.
- ✅ **Platform deployment targets already current** - macOS 12.0 and iOS 15.0 match the Flutter 3.50.1 templates; nothing to bump.
- ✅ **`build_runner 2.17` / `build 5.0.0` / `hive_ce_generator 1.12.1`** - The `build 4 → 5` major bump was the main risk of this upgrade, but the generator produces **byte-identical** `lib/hive/*.g.dart` / `hive_adapters.g.yaml` / `hive_registrar.g.dart`. Note that `--delete-conflicting-outputs` is **removed and ignored** in build_runner 2.17 (it prints `These options have been removed and were ignored`), so plain `dart run build_runner build` is the correct command.
- ⚠️ **`material_ui` is coupled to the Flutter SDK release** - `^1.11.1` was correct for 3.50.1; now `^1.14.0` on Flutter 3.50.4 (see the 3.50.4 section above). A future `flutter upgrade` may require a different `material_ui` version, so re-resolve it instead of assuming `any` is harmless.

### SDK & Android Toolchain (2026-09-19) — superseded by later upgrades above
- ✅ **Flutter SDK** - Was **3.47.6** stable (Dart 3.13.5). Project is analyzer-clean and builds for both macOS and Android.
- ✅ **CachedNetworkImage 4.0.0** - Bumped from 3.4.1. It pulls in `material_ui 1.3.0` and `cupertino_ui 1.1.0` (Flutter's decoupling of Material/Cupertino out of the SDK). The three `CachedNetworkImage` call sites (`lib/widgets/waterfall_item.dart:35`, `lib/widgets/search_tile.dart:28`, `lib/screens/item_detail.dart:288`) needed **no code changes** — `imageUrl`, `memCacheWidth`, `placeholder`, and `errorWidget` are unchanged in v4. *(The deferred `material_ui` import migration has since been completed; see the 3.50.1 section above.)*
- ✅ **Android toolchain aligned with the Flutter 3.47.x template** - Gradle 8.14→**9.3.1**, AGP 8.12.1→**9.1.0**, Kotlin 2.2.20→**2.4.0** (`android/gradle/wrapper/gradle-wrapper.properties`, `android/settings.gradle.kts`). Required because Flutter launches Gradle with Android Studio's bundled **JDK 25**, and Gradle 8.14 only supports up to Java 24. A fresh `flutter create` on 3.47.x ships the same versions, so no `flutter config --jdk-dir` workaround is needed.
- ✅ **`android/gradle.properties` aligned with the template** - Removed `android.enableJetifier` (AGP 9 dropped Jetifier support) and set `android.builtInKotlin=false` / `android.newDsl=false` to the template defaults.
- ✅ **macOS deployment target auto-bumped 10.15 → 12.0** - Flutter rewrote `macos/Podfile` and `macos/Runner.xcodeproj/project.pbxproj` on the first 3.47.x build.
- ✅ **`build_runner` / `analyzer` unblocked** - `build_runner 2.16.1` with `analyzer 14.4.0` in the lock (the old `analyzer <11` ceiling came from Isar and is gone; see the Hive CE migration below).
- ⚠️ **Isar Swift Package Manager gap** - *(Obsolete: Isar was removed in the Hive CE migration below; there are no CocoaPods left on macOS or iOS.)*

### iOS: SPM & UIScene Migration (2026-09-20)
Generated by running a build/`pub get` under Flutter 3.47.5, which enables Swift Package Manager for iOS plugins and migrates the app to the UIScene lifecycle. All changes are confined to `ios/`.
- ✅ **iOS deployment target 13.0 → 15.0** - `ios/Podfile` (`platform :ios, '15.0'`) and `IPHONEOS_DEPLOYMENT_TARGET = 15.0` in all three Runner build configs (`ios/Runner.xcodeproj/project.pbxproj`). `MinimumOSVersion` removed from `ios/Flutter/AppFrameworkInfo.plist` (the target now lives only in the Xcode project).
- ✅ **SPM enabled for iOS plugins** - `ios/Runner.xcodeproj/project.pbxproj` gained a `FlutterGeneratedPluginSwiftPackage` local package (`Flutter/ephemeral/Packages/...`), added to the Runner target's `packageProductDependencies`, frameworks build phase, and the project's `packageReferences`.
- ✅ **`prepare` build pre-action** - `ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme` runs `xcode_backend.sh prepare` before the build so SPM sees the generated plugin package.
- ✅ **Plugins moved off CocoaPods** - `path_provider_foundation`, `share_plus`, and `shared_preferences_foundation` dropped from `ios/Podfile.lock` (resolved via SPM now). `isar_community_flutter_libs` remains a Pod. CocoaPods 1.16.2 → 1.17.0.
- ✅ **UIScene lifecycle** - `ios/Runner/Info.plist` adds `UIApplicationSceneManifest` (single scene, `FlutterSceneDelegate`, `Main` storyboard). `ios/Runner/AppDelegate.swift` now conforms to `FlutterImplicitEngineDelegate` and registers plugins via `didInitializeImplicitFlutterEngine(_:)` instead of `didFinishLaunchingWithOptions`.

### Isar → Hive CE Migration (2026-09-26)
Replaced the abandoned Isar database with Hive CE. Existing Isar data was test-only and intentionally discarded (no data migration).
- ✅ **Dependencies** - Removed `isar_community`, `isar_community_flutter_libs`, `isar_community_generator`. Added `hive_ce ^2.20.0`, `hive_ce_flutter ^2.3.4`, `hive_ce_generator ^1.11.3`. `build_runner` bumped `2.15.1 → 2.16.1`, `analyzer` now `14.4.0` — the **`analyzer <11` blocker is gone**; all direct and dev dependencies are up-to-date.
- ✅ **Adapters** - Single registry `lib/hive/hive_adapters.dart` using `@GenerateAdapters([...])` (20 classes + 2 enums). Generates `hive_adapters.g.dart`, `hive_adapters.g.yaml` (schema — committed) and `hive_registrar.g.dart`.
- ✅ **Models de-annotated** - Removed all `@collection`, `@embedded`, `@enumerated`, `@ignore` annotations plus every Isar import/`part`. `Item.id` is now a plain `int` (default `-1` = unsaved) assigned from `Box.add()`.
- ✅ **`Database` rewritten on Hive CE** - `Hive.initFlutter()` + `Hive.registerAdapters()` + `openBox<Item>('items')`; `watch()` replaces `watchLazy()`; `apiId` lookups scan `box.values` (Isar never indexed `apiId` either). Method signatures unchanged, so callers were untouched.
- ✅ **No native dependency** - Removing `isar_community_flutter_libs` eliminated the last CocoaPods-only plugin. CocoaPods integration was then removed on **both macOS and iOS** (`pod deintegrate`, deleted `Podfile`/`Podfile.lock`, stripped the Pods `#include?` lines from the xcconfigs, and removed the Pods workspace references). Both platforms now build on **Swift Package Manager alone**; `flutter build macos --debug` and `flutter build ios --no-codesign` both pass with no CocoaPods step, and the SPM warning is gone.
- ✅ **Verified** - `flutter analyze` clean; `build_runner` generates; a Hive round-trip test (game + book payloads, nested objects, lists, enums, `isAdded` exclusion) passed; `flutter build macos --debug` and `flutter build apk --debug` succeeded; app launched on an Xperia XZ2 (Android 15) past the splash with no crashes.
- ⏭️ **Deferred** - Cloud sync (per-user, multi-device) remains unstarted.

---

## Website & Privacy

- `site/` is the static GitHub Pages site (no build step): `site/index.html` is the landing page and `site/privacy/index.html` is the canonical privacy policy.
- `.github/workflows/pages.yml` deploys `site/` on pushes to `main` touching `site/**` or the workflow. GitHub Pages must be enabled with **Source: GitHub Actions**.
- Live URLs: <https://ovilaro.github.io/mosaic/> and <https://ovilaro.github.io/mosaic/privacy/>. The privacy URL is set in App Store Connect (App Privacy and TestFlight Test Information).
- Public iOS TestFlight beta (Beta App Review passed): <https://testflight.apple.com/join/nk2hHvk3>. Android APK: <https://github.com/ovilaro/mosaic/releases/latest>.
