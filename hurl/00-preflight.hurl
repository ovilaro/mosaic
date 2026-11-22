# Environment preflight.
#
# Fails immediately when .env is missing or incomplete, instead of letting a
# request go out with an empty credential.
#
# Run from the repo root:
#   hurl --secrets-file .env hurl/00-preflight.hurl
#
# A missing .env is caught by hurl itself before any request is sent
# ("failed to read variables file"). This file catches the other case: a .env
# that exists but does not define every key the collection needs.
#
# The request itself is deliberately cheap and not an API call: robots.txt is
# plain text and costs Open Library nothing.

GET https://openlibrary.org/robots.txt
User-Agent: {{OPEN_LIBRARY_USER_AGENT}}

HTTP 200
[Asserts]
variable "IGDB_CLIENT_ID" exists
variable "IGDB_CLIENT_SECRET" exists
variable "OPEN_LIBRARY_USER_AGENT" exists
