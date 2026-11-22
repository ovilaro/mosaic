# Open Library book search.
#
# Mirrors OpenLibraryService.search() in lib/services/open_library_service.dart,
# with the same fields list the app requests.
# Run from the repo root:
#   hurl --secrets-file .env hurl/openlibrary/search.hurl
#
# hurl percent-encodes each [Query] value, so the term is written plainly
# (writing "%20" would be sent as a literal "%2520").

GET https://openlibrary.org/search.json
User-Agent: {{OPEN_LIBRARY_USER_AGENT}}
[Query]
q: mitologia dels paisos catalans
fields: key,title,subtitle,author_name,number_of_pages_median,person,place,subject,first_publish_year,editions,editions.publish_date,editions.isbn,editions.key,editions.title,editions.subtitle,editions.author_name,editions.cover_i,editions.format,editions.publisher,editions.language

HTTP 200
[Asserts]
jsonpath "$.docs[0].key" exists
jsonpath "$.docs[0].title" exists
