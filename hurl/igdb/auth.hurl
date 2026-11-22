# IGDB / Twitch OAuth — app access token.
#
# Mirrors _auth() in lib/services/igdb_service.dart.
# Run from the repo root (credentials come from the gitignored .env):
#   hurl --secrets-file .env hurl/igdb/auth.hurl
#
# The client id and secret are never written here; they are injected from .env.
# Sending them as a form body keeps the secret out of the URL.

POST https://id.twitch.tv/oauth2/token
[Form]
client_id: {{IGDB_CLIENT_ID}}
client_secret: {{IGDB_CLIENT_SECRET}}
grant_type: client_credentials

HTTP 200
[Captures]
igdb_access_token: jsonpath "$.access_token"
[Asserts]
jsonpath "$.token_type" == "bearer"
jsonpath "$.expires_in" > 0
