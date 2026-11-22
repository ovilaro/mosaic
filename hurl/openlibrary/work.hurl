# Open Library work details (description, subjects, authors, excerpts).
#
# Mirrors OpenLibraryService.getWorkDetails() in lib/services/open_library_service.dart.
# Run from the repo root:
#   hurl --secrets-file .env hurl/openlibrary/work.hurl
#
# No "fields" query param: /works/{id}.json ignores it and returns the full record.
# Change ol_work_id below (or override it with --variable) to inspect another work.

GET https://openlibrary.org/works/{{ol_work_id}}.json
User-Agent: {{OPEN_LIBRARY_USER_AGENT}}
[Options]
variable: ol_work_id=OL5973391W

HTTP 200
[Asserts]
jsonpath "$.title" exists
jsonpath "$.key" exists
