# IGDB game search — the endpoint the app uses for games.
#
# Mirrors IgdbService.search() in lib/services/igdb_service.dart.
# Run from the repo root:
#   hurl --secrets-file .env hurl/igdb/games.hurl
#
# The token entry is repeated on purpose: hurl runs each file independently,
# so {{igdb_access_token}} has to be captured in the same file.
#
# "limit 20" keeps the output readable; the app sends "limit 100".

POST https://id.twitch.tv/oauth2/token
[Form]
client_id: {{IGDB_CLIENT_ID}}
client_secret: {{IGDB_CLIENT_SECRET}}
grant_type: client_credentials

HTTP 200
[Captures]
igdb_access_token: jsonpath "$.access_token"

POST https://api.igdb.com/v4/games
Client-ID: {{IGDB_CLIENT_ID}}
Authorization: Bearer {{igdb_access_token}}
Accept: application/json

```
search "last of us";
fields name, cover.url, first_release_date, game_modes.name, genres.name, platforms.name, summary, storyline, themes.name, game_type.type;
limit 20;
```

HTTP 200
[Asserts]
jsonpath "$[0].id" exists
jsonpath "$[0].name" exists
