# Next steps — Mosaic post-0.1.0

Proposal for review. Based on a look through `../recreatium` (the native SwiftUI rewrite of
Mosaic): its `docs/parity.md` (27 defects in the Flutter Mosaic, each with a requirement), its
Swift reference implementations, its QA passes and its publishing/contract docs.

Nothing in this document has been implemented.

## Where Mosaic is now

- 0.1.0 released: Android APK on GitHub Releases, iOS public TestFlight beta.
- Released at `e3ce6ef`; the only working-tree change since is this file (untracked).
- Open `TODO.md` items: IGDB auth behind a proxy before App Store, in-app Privacy Policy link,
  `hurl/` on Windows, `hurl/` in CI, Open Library 250 ms throttle too fast.
- Known gaps already listed in `AGENTS.md`: missing error handling in some async paths, detail
  retry, IGDB rate limiter drops requests, N+1 added-check in search, search race/pagination,
  eager `ListView`, full `Scaffold` rebuilds, uncached `getItemsWithStatus()`.

## What Recreatium offers

| Recreatium artefact | What it gives Mosaic |
|---|---|
| `docs/parity.md` | Canonical table of 27 Mosaic defects with platform-neutral requirements and acceptance criteria. Each row names the Mosaic file. |
| `ios/Packages/MosaicCore/Sources/MosaicCore/Networking/` | Reference fixes: `RateLimiter.swift`, `IGDBClient.swift` (query escaping, token expiry margin, 401 retry once), `OpenLibraryClient.swift` (400 ms), `SearchService.swift` (concurrent fan-out, generation guard, paging, dedupe), `DetailService.swift` (pending/complete/failed), `ImageDiskCache.swift`. |
| `ios/Packages/MosaicCore/Sources/MosaicCore/Store/` + `docs/data-contract.md` §6 | Deterministic ids, uniqueness/tombstones, and the `mosaic-collection` export/import format with shared fixtures (`shared/fixtures/export/`) and a verifier. |
| `ios/Mosaic/Features/` (`SearchViewModel.swift`, `DetailViewModel.swift`, `ItemShare.swift`, `PrivacyView.swift`, `AboutView.swift`, `Strings.swift`) | Search UX (debounce, scopes, recents on submit, per-source errors, lazy rows), detail/share hardening, in-app privacy statement and About screen. |
| `docs/qa/` (6 dated passes) | Hands-on findings that likely still exist in Mosaic: recent-search prefixes, filter indicator only by colour, book covers via slow OLID redirect, share text format, Refresh Date UX, delete confirmation anchoring. |
| `docs/learning/IOS*.md` | Short concept notes per phase — useful as a checklist of what each fix proves. |
| `docs/publishing.md` | Release audit commands (secrets, paths, signing), hosted privacy URL, and the recorded IGDB client-secret decision (accepted for beta; proxy before App Store). |
| `.github/workflows/contract.yml` | Minimal CI pattern (contract verifier) — analogous to a `flutter analyze` + `flutter test` workflow. |
| Recreatium M2 (live sync, SER1–SER3 / IOS10) | Not relevant to Mosaic now; sync remains deferred. |

## Proposed phases

### Phase 0 — Organise docs (do first)

Today Mosaic's history and backlog live inside a long `AGENTS.md` plus `TODO.md`. Split by role,
following Recreatium's layout:

- **New `docs/parity.md`** — adapt Recreatium's 27-row table to Mosaic (drop the iOS/Android
  acceptance columns and phase IDs; keep the defect and requirement text and the Mosaic file
  names), add a `Status` column (`open` / `partial` / `fixed` / `n/a`) and a Mosaic file/test
  reference per row. Pre-mark the known starting statuses: **row 15** `n/a (Dart)` (Dart's
  `LinkedHashMap` is insertion-ordered, so Map order is deterministic in Mosaic), **row 19**
  `partial` (`isAdded` is already runtime-only via `AdapterSpec` ignored fields; only the bulk
  query remains), **row 21** `partial` (`User-Agent` is already sent on every call and tested;
  only the 400 ms spacing is open). This becomes the canonical backlog.
- **New `docs/status.md`** — where the project is (0.1.0 released, TestFlight/APK live), the
  current phase and the next action; updated at the end of every phase.
- **New `docs/qa/README.md`** — index for dated hands-on passes (one file per pass, with
  findings/options/decision). Seed with the Recreatium QA findings that still apply to Mosaic
  marked as `from recreatium`.
- **New `docs/publishing.md`** — release audit checklist adapted from Recreatium (secrets/paths
  greps, gitleaks/trufflehog), the hosted privacy URL, and the recorded IGDB-secret decision
  (accepted for beta; proxy before App Store).
- **Slim `TODO.md`** — keep only decisions/open questions and link to `docs/parity.md` and
  `docs/status.md`.
- **Slim `AGENTS.md`** — keep architecture, conventions and the machine guidance (Hive workflow,
  adapter regeneration, hurl usage, testing strategy, anti-patterns, commands); move only the
  dated "Verified Changes" narrative and fixed-bug history into `docs/status.md` /
  `docs/parity.md`, leaving pointers.

### Phase 1a — Network services (small, no schema or UI change)

Parity rows 1, 2, 21, 22; references in Recreatium
`ios/Packages/MosaicCore/Sources/MosaicCore/Networking/` (`RateLimiter.swift`, `IGDBClient.swift`,
`OpenLibraryClient.swift`).

- `lib/services/igdb_service.dart`: rate limiter waits instead of dropping (rows 1); escape `\`,
  `"`, strip CR/LF in the search body (`IGDBQuery.escapedTerm`, row 2).
- `lib/services/open_library_service.dart`: spacing 400 ms (from 250 ms, row 21); `User-Agent`
  is already always sent and tested.
- `lib/models/igdb/igdb_auth_result.dart` / `IgdbService._auth()`: expiry
  `issued + expires_in − 300 s`; retry once on 401 (row 22).
- Tests: new `test/services/igdb_service_test.dart` (MockClient + injectable clock); extend
  `test/services/open_library_service_test.dart`; port relevant cases from
  `MosaicCoreTests/NetworkingClientTests.swift` and `RateLimiterTests.swift`.
- Mark rows 1, 2, 21, 22 `fixed` in `docs/parity.md`.

### Phase 1b — Model, store and detail UI (medium; touches Hive schema)

Parity rows 12, 13, 14, 16, 17, 18, 20; references: `DetailService.swift`,
`DetailViewModel.swift`, `ItemShare.swift`, `Item+Display.swift`, `Store/ItemRepository.swift`.

- `lib/provider/mosaic_data.dart` + `lib/screens/item_detail.dart`: detail state
  `pending → complete | failed` with Retry; keep the pending flag until success; no network I/O
  from `build()` (rows 12, 13). This replaces the `needsDetailRequest` bool with a `detailState`
  enum — a new Hive field, so it needs `dart run build_runner build` and a
  `hive_adapters.g.yaml` bump (backward compatible: existing records read as the default).
- `lib/screens/item_detail.dart` share: 10 s timeout, no force-unwrap, text-only fallback,
  blank-line `Title (Author, Year)` / `Title (Year)` format (row 17).
- `lib/models/item.dart`: cover precedence prefers search-edition `cover_i` over the work-OLID
  redirect and drops `?default=false` (row 16). No API change is needed: `editions.cover_i` is
  already requested in the Open Library search `fields` (`open_library_service.dart:47`), so only
  `thumb`/`coverBig` change. Also remove payload force-unwraps (row 14).
- `lib/services/database.dart`:
  - Row 18: the double write in `write()` (`database.dart:60-69`) is deliberate under Hive CE
    (`Box.add` stores the value before the key is known, so the second `put` stamps `id`). Don't
    blindly "write once": the real fix is to stop persisting `id` — ignore it in the adapter like
    `isAdded` and always derive it from the box key (`get`/`getAllItems` already stamp it). Then
    the second write disappears naturally.
  - Row 20: Hive has no constraints, so uniqueness is app-level: check-on-add → update the
    existing record in place instead of adding a duplicate (`deleteItemApiId` already deletes all
    matches).
  - Derive added-state from one bulk `addedApiIds()` scan instead of the N+1 `isApiIdAdded()`
    (`isAdded` is already runtime-only — row 19 `partial`).
- Tests: extend `test/services/database_test.dart`, `test/models/item_test.dart`,
  `test/provider/mosaic_data_test.dart`; port relevant cases from `DetailTests.swift`,
  `ItemShareTests.swift`, `StoreTests.swift`.
- Mark rows 12–14, 16–20 `fixed` in `docs/parity.md`.

### Phase 2 — Search (medium)

Parity rows 3–7, 19, 23 plus QA round-1 #5. References: `SearchService.swift`,
`SearchViewModel.swift`.

- Concurrent IGDB + Open Library fan-out, interleaved `game, book, …`.
- Generation guard/cancellation: newest query always wins.
- Bulk added-set query per page; `ListView.builder`; pagination 50/page per source with dedupe by
  `(category, apiId)` (IGDB gains `offset`, Open Library gains `page`).
- Per-source progress, retry, real empty state, recent searches persisted (last 8) and recorded
  on submit only.
- Files: `lib/provider/mosaic_data.dart`, `lib/screens/search.dart`,
  `lib/services/preferences.dart`, tests in `test/provider/mosaic_data_test.dart`.

### Phase 3 — Performance & UI polish (bigger)

Parity rows 8–10, 24–26. References: `CollectionViewModel.swift`, `Item+Display.swift`,
`ImageDiskCache.swift`, `Theme.swift`.

- Cache or query-time `getItemsWithStatus()`; scope rebuilds with `Selector` instead of a
  `Consumer` around the whole `Scaffold`.
- Display snapshot computed once at write time (keeps getters cheap).
- Bundle Inter in `assets/fonts` and drop runtime `google_fonts` download (offline text).
- Accessibility: scalable text styles and labels on images/icons; grid bottom inset so the FAB
  clears the last row.

### Phase 4 — Settings: Privacy + About

- Add an in-app privacy statement with a link to <https://ovilaro.github.io/mosaic/privacy/> and
  an About section (version, IGDB/Open Library attribution, licence, acknowledgements),
  mirroring `PrivacyView.swift` / `AboutView.swift`.
- Adds `url_launcher` (or an in-app text screen if you prefer no plugin). Updates
  `lib/screens/settings.dart` and closes the TODO entry.

### Phase 5 — Process & tooling

- Write one Mosaic QA pass in `docs/qa/` recording the Recreatium-derived findings still open in
  Mosaic (filter indicator beyond colour, recent-search prefixes, record on submit, delete
  confirmation anchoring, share format, Refresh Date UX).
- Run the publishing audit from `docs/publishing.md`; record results.
- Replace/decide the `hurl/` question: add an opt-in live API test gated by an env var (parity
  row 27) or keep hurl; add a minimal GitHub Action for `flutter analyze` + `flutter test`.

### Phase 6 — Decide only: export/import interop

Recreatium's `docs/data-contract.md` §6 (`mosaic-collection`, `schemaVersion: 1`, UUIDv5 ids,
all-or-nothing replace, shared export fixtures) would let collections move between Mosaic and
Recreatium. Only plan a phase for this if Mosaic should interoperate; otherwise note it as out of
scope in `docs/status.md`.

## Suggested order

1. Phase 0 (docs).
2. Phase 1a — the small service fixes (rows 1, 2, 21, 22): narrow, no schema or UI change, each
   with a reference implementation and test pattern.
3. Phase 1b — model/store/detail fixes (rows 12–14, 16–20), including the adapter regen.
4. Phase 2 — search UX/perf.
5. Phase 4 — Privacy/About.
6. Phase 5 — QA pass doc, publishing audit, minimal CI.
7. Phase 3 — performance & UI polish (bigger; can run later, explicitly deferred until then).
8. Decide Phase 6 (export/import interop).

## Verification per phase

- `flutter analyze` clean; `flutter test` green with new tests named in `docs/parity.md`.
- Docs updated in the same change (`docs/status.md`, `docs/parity.md`, `TODO.md`).
- No git history commands; changes left in the working tree.

## Open decisions

- Should Mosaic keep tracking Recreatium behaviour, or only cherry-pick cheap correctness fixes?
- Is export/import interop with Recreatium wanted (Phase 6)?
- OK to add `url_launcher` for the privacy link?
