# hurl — HTTP requests for Mosaic's APIs

Plain-text HTTP requests for the two APIs the app talks to, runnable from the
terminal on macOS and Windows. They replace the earlier Bruno collection.

Nothing in this folder contains a credential: every secret is a `{{…}}`
placeholder filled from the gitignored `.env` at the repo root — the same file
`lib/api_keys.dart` reads at runtime.

## What is here

| File | Mirrors | Endpoint |
|---|---|---|
| `00-preflight.hurl` | — | `GET openlibrary.org/robots.txt` + checks `.env` has all three keys |
| `igdb/auth.hurl` | `IgdbService._auth()` | `POST id.twitch.tv/oauth2/token` |
| `igdb/games.hurl` | `IgdbService.search()` | `POST api.igdb.com/v4/games` |
| `igdb/search.hurl` | — | `POST api.igdb.com/v4/search` (ids + names only) |
| `openlibrary/search.hurl` | `OpenLibraryService.search()` | `GET /search.json` |
| `openlibrary/work.hurl` | `OpenLibraryService.getWorkDetails()` | `GET /works/{ol_work_id}.json` |
| `openlibrary/edition.hurl` | `OpenLibraryService.getEditionDetails()` | `GET /books/{ol_edition_id}.json` |

Each IGDB file fetches its own OAuth token first: hurl runs every file
independently, so a token captured in `auth.hurl` is not visible to its
siblings. That costs one extra token request and buys standalone, parallel-safe
files.

Every response is asserted (`HTTP 200` plus a few `jsonpath` checks), so the
folder doubles as a smoke test.

## Install

Requires **hurl ≥ 7.1** (`--secrets-file` was added in 7.1.0; verified here on
8.1.0). `hurlfmt` ships with it.

- **macOS:** `brew install hurl`
- **Windows:** `winget install hurl`, or `scoop install hurl`, or
  `choco install hurl`. Upstream notes the Visual C++ Redistributable is
  required; it is not bundled.

## Configure (once, by you)

`.env.example` is a **template, not a working config**. Copy it to `.env` and
put in your own real values — the placeholder strings will not authenticate:

```
IGDB_CLIENT_ID=…
IGDB_CLIENT_SECRET=…
OPEN_LIBRARY_USER_AGENT=YourApp/1.0 (you@example.com)
```

`.env` is gitignored and is the only place these values are stored. Never paste
a literal into a `.hurl` file.

## Run

All commands are run from the repo root and are identical in PowerShell and
bash.

```shell
# 1. Is the environment ready? (fails fast on a missing or incomplete .env)
hurl --secrets-file .env hurl/00-preflight.hurl

# 2. One request, body printed to stdout
hurl --secrets-file .env hurl/igdb/games.hurl

# 3. Everything, test mode (no bodies, pass/fail summary)
hurl --test --secrets-file .env hurl/

# 4. Debug
hurl --secrets-file .env --very-verbose hurl/openlibrary/work.hurl
```

`--secrets-file` (not `--variables-file`) is the recommended form: hurl treats
every value in the file as a secret, so `--verbose`/`--very-verbose` output and
the HTML/JSON/JUnit reports redact them. `--variables-file .env` works too and
is the fallback below hurl 7.1, but then a verbose run prints the credentials.

Passing a directory (`hurl/`) rather than a glob keeps Windows and Unix shells
behaving the same.

## When something fails

| Situation | Exit | Message |
|---|---|---|
| `.env` missing (or `--secrets-file` path wrong) | **1** | `error: Variables file .env does not exist` |
| `.env` present but a key is missing | **3** | `error: Undefined variable` at the request line using it |
| Same, but via `00-preflight.hurl` | **4** | `error: Assert failure` naming the missing variable, e.g. `variable "IGDB_CLIENT_ID" exists` |
| Everything present | **0** | — |

There are deliberately no default values in the files: a default would send an
empty credential and surface as a confusing 401 instead of an environment error.

Other things worth knowing:

- **401 from IGDB** → the client id/secret in `.env` are wrong or the Twitch app
  secret was rotated.
- **429 from IGDB** → the limit is 4 req/s (the app throttles at 250 ms, exactly
  that ceiling).
- **429 from Open Library** → unidentified requests get 1 req/s, identified
  (`User-Agent` with app name + e-mail) get 3 req/s.

## API notes (verified 2026-11-22)

**IGDB**

- Auth: `POST https://id.twitch.tv/oauth2/token` with `client_id`,
  `client_secret`, `grant_type=client_credentials`. The docs show these on the
  query string; they are sent here as a form body instead so the secret never
  appears in a URL.
- Requests: base `https://api.igdb.com/v4`, headers `Client-ID` +
  `Authorization: Bearer …`, query in the request body (APICalypse syntax).
- `/v4/search` is a current endpoint (characters, collections, games, platforms,
  themes) and returns ids + names only — hydrate a game id through
  `igdb/games.hurl`.
- Rate limit 4 req/s.
- The `fields` list in `igdb/games.hurl` is the app's own list, and every field
  still resolves today — including `game_type.type` and `themes.name` (both
  returned data), so the enum-to-table migration has not broken them yet.
  `limit 20` keeps the output readable; the app sends `limit 100`.

**Open Library**

- Works: `/works/{id}.json`. Editions: `/books/{id}.json` — an `M` OLID is an
  edition, never a work.
- Neither detail endpoint honours `fields`; both return the full record. The
  old Bruno requests sent `?fields=…` (and a `exerpts` typo) — dropped.
- `search.json` does honour `fields`, and the file sends the app's exact list.
- `User-Agent` with app name + contact e-mail is required for the higher rate
  limit; `search.json` also serves `limit`.
- `robots.txt` is used by the preflight file so the check costs no API quota.

## Notes

- The sample ids are just samples: `ol_work_id` and `ol_edition_id` sit in the
  `[Options]` block of their files and can also be overridden with
  `--variable ol_work_id=OL…W`.
- `hurl` only needs `PATH` access; no editor extension or plugin is required.
