# Open Library edition details (publisher, pages, ISBN, contributions).
#
# Mirrors OpenLibraryService.getEditionDetails() in lib/services/open_library_service.dart.
# Run from the repo root:
#   hurl --secrets-file .env hurl/openlibrary/edition.hurl
#
# Editions live at /books/{id}.json — an "M" OLID is an edition, not a work.
# No "fields" query param: the endpoint ignores it and returns the full record.
# Change ol_edition_id below (or override it with --variable) to inspect another edition.

GET https://openlibrary.org/books/{{ol_edition_id}}.json
User-Agent: {{OPEN_LIBRARY_USER_AGENT}}
[Options]
variable: ol_edition_id=OL12380676M

HTTP 200
[Asserts]
jsonpath "$.title" exists
jsonpath "$.key" exists
