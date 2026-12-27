# TODO

Short, dated, actionable checklist of pending or unverified work. Architecture
and rationale live in `AGENTS.md`; this file is only the list. Keep it short and
delete entries when they are done.

## Post-beta follow-ups (not required for the 0.1.0 public TestFlight/APK portfolio release)

- [ ] Move IGDB authentication behind a small proxy before a public App Store release;
      the current APK/IPA still bundles `IGDB_CLIENT_SECRET` through the `.env` asset.
- [ ] Add an in-app Privacy Policy link (Settings → Privacy Policy) before submitting to
      the public App Store (the URL is already on GitHub Pages and in App Store Connect).

## Pending verification

- [ ] Run `hurl --test --secrets-file .env hurl/` on Windows (PowerShell) and
      confirm all 7 files pass. Everything else about `hurl/` was verified on
      macOS on 2026-11-22; Windows is still untested.
- [ ] Decide whether `hurl/` should ever run in CI. If yes, `--test` plus
      `--report-junit` covers it and the files need no changes — but CI would
      need the three `.env` values as secrets.

## Follow-ups found while porting the API requests (2026-11-22)

- [ ] Open Library throttling: `OpenLibraryService` waits 250 ms between
      requests (4 req/s), which is above Open Library's documented limits —
      3 req/s for identified requests and 1 req/s for unidentified ones.
