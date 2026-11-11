import 'package:flutter_test/flutter_test.dart';
import 'package:mosaic/models/item.dart';
import 'package:mosaic/models/open_library/open_library_work.dart';

Item _bookWithExcerpts(List<OpenLibraryExcerpt> excerpts) {
  return Item()
    ..itemCategory = ItemCategory.book
    ..openLibraryWork = OpenLibraryWork(excerpts: excerpts);
}

void main() {
  test('skips excerpts without text', () {
    final item = _bookWithExcerpts([
      OpenLibraryExcerpt(excerpt: null),
      OpenLibraryExcerpt(excerpt: '   '),
      OpenLibraryExcerpt(excerpt: 'Real text'),
    ]);

    expect(item.storyInfo, {'Excerpt': 'Real text'});
  });

  test('numbers duplicate comments', () {
    final item = _bookWithExcerpts([
      OpenLibraryExcerpt(comment: 'first sentence', excerpt: 'A'),
      OpenLibraryExcerpt(comment: 'first sentence', excerpt: 'B'),
    ]);

    expect(item.storyInfo, {
      'first sentence': 'A',
      'first sentence 2': 'B',
    });
  });

  test('numbers excerpts without comment', () {
    final item = _bookWithExcerpts([
      OpenLibraryExcerpt(excerpt: 'A'),
      OpenLibraryExcerpt(comment: '  ', excerpt: 'B'),
    ]);

    expect(item.storyInfo, {'Excerpt': 'A', 'Excerpt 2': 'B'});
  });

  test('keeps unique comments unchanged', () {
    final item = _bookWithExcerpts([
      OpenLibraryExcerpt(comment: 'Opening', excerpt: 'A'),
      OpenLibraryExcerpt(comment: 'first sentence', excerpt: 'B'),
    ]);

    expect(item.storyInfo, hasLength(2));
    expect(item.storyInfo.keys, containsAll(['Opening', 'first sentence']));
  });

  test('keeps counting beyond two duplicates', () {
    final item = _bookWithExcerpts([
      OpenLibraryExcerpt(comment: 'x', excerpt: 'A'),
      OpenLibraryExcerpt(comment: 'x', excerpt: 'B'),
      OpenLibraryExcerpt(comment: 'x', excerpt: 'C'),
    ]);

    expect(item.storyInfo, {'x': 'A', 'x 2': 'B', 'x 3': 'C'});
  });
}
