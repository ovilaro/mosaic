# IGDB cross-entity search (characters, collections, games, platforms, themes).
#
# This is the "/v4/search" endpoint, which returns ids and names only.
# Use igdb/games.hurl to hydrate a game id into full metadata.
#
# Mirrors the "search" request of the same body in IgdbService.search().
# Run from the repo root:
#   hurl --secrets-file .env hurl/igdb/search.hurl

POST https://id.twitch.tv/oauth2/token
[Form]
client_id: {{IGDB_CLIENT_ID}}
client_secret: {{IGDB_CLIENT_SECRET}}
grant_type: client_credentials

HTTP 200
[Captures]
igdb_access_token: jsonpath "$.access_token"

POST https://api.igdb.com/v4/search
Client-ID: {{IGDB_CLIENT_ID}}
Authorization: Bearer {{igdb_access_token}}
Accept: application/json

```
search "Undead Nightmare";
fields *;
limit 20;
```

HTTP 200
[Asserts]
jsonpath "$[0].id" exists
jsonpath "$[0].name" exists
