import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mosaic/services/open_library_service.dart';

String fixture(String name) => File('test/fixtures/$name').readAsStringSync();

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'OPEN_LIBRARY_USER_AGENT=MosaicTest/1.0');
  });

  test('getEditionDetails requests /books and parses contributions', () async {
    final requested = <Uri>[];
    final client = MockClient((request) async {
      requested.add(request.url);
      return http.Response(
        fixture('open_library_edition.json'),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final service = OpenLibraryService(httpClient: client);

    final edition = await service.getEditionDetails('OL7353617M');

    expect(requested, hasLength(1));
    expect(requested.single.path, '/books/OL7353617M.json');
    expect(requested.single.queryParameters, isEmpty);
    expect(edition, isNotNull);
    expect(edition!.title, 'Fantastic Mr. Fox');
    expect(edition.publishers, ['Puffin']);
    expect(edition.contributions, ['Tony Ross (Illustrator)']);
  });

  test('sequential detail requests are throttled instead of dropped', () async {
    final requested = <Uri>[];
    final client = MockClient((request) async {
      requested.add(request.url);
      final body = request.url.path.startsWith('/works/')
          ? fixture('open_library_work.json')
          : fixture('open_library_edition.json');
      return http.Response(body, 200);
    });
    final service = OpenLibraryService(httpClient: client);

    final work = await service.getWorkDetails('OL27448W');
    final edition = await service.getEditionDetails('OL7353617M');

    // Regression: the old rate limiter returned null for the second call
    // because it ran less than 250 ms after the first one.
    expect(requested, hasLength(2));
    expect(work, isNotNull);
    expect(edition, isNotNull);
  });

  test('getWorkDetails parses description and excerpts', () async {
    final client = MockClient(
      (_) async => http.Response(fixture('open_library_work.json'), 200),
    );
    final service = OpenLibraryService(httpClient: client);

    final work = await service.getWorkDetails('OL27448W');

    expect(work, isNotNull);
    expect(work!.description, 'An epic high-fantasy novel.');
    expect(work.excerpts, hasLength(1));
    expect(work.excerpts!.single.excerpt, 'One Ring to rule them all.');
  });

  test('network failures return null instead of throwing', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('offline'),
    );
    final service = OpenLibraryService(httpClient: client);

    expect(await service.getWorkDetails('OL27448W'), isNull);
    expect(await service.getEditionDetails('OL7353617M'), isNull);
  });

  test('sends the Open Library User-Agent header', () async {
    String? userAgent;
    final client = MockClient((request) async {
      userAgent = request.headers['User-Agent'];
      return http.Response(fixture('open_library_work.json'), 200);
    });

    await OpenLibraryService(httpClient: client).getWorkDetails('OL27448W');

    expect(userAgent, 'MosaicTest/1.0');
  });
}
