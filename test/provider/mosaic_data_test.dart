import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mosaic/models/item.dart';
import 'package:mosaic/models/open_library/open_library_edition.dart';
import 'package:mosaic/models/open_library/open_library_search.dart';
import 'package:mosaic/models/open_library/open_library_work.dart';
import 'package:mosaic/provider/mosaic_data.dart';
import 'package:mosaic/screens/filters.dart';
import 'package:mosaic/services/database.dart';
import 'package:mosaic/services/open_library_service.dart';
import 'package:mosaic/services/preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeOpenLibraryService extends OpenLibraryService {
  _FakeOpenLibraryService({this.work, this.edition});

  final OpenLibraryWork? work;
  final OpenLibraryEdition? edition;
  final requestedWorkOlids = <String>[];
  final requestedEditionOlids = <String>[];

  @override
  Future<OpenLibraryWork?> getWorkDetails(String olid) async {
    requestedWorkOlids.add(olid);
    return work;
  }

  @override
  Future<OpenLibraryEdition?> getEditionDetails(String olid) async {
    requestedEditionOlids.add(olid);
    return edition;
  }
}

Item _item({
  required ItemStatus status,
  required ItemCategory category,
  required DateTime created,
}) {
  return Item()
    ..itemStatus = status
    ..itemCategory = category
    ..dateTimeCreated = created
    ..dateTimeModified = created;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Preferences.instance.init();
  });

  test('isFilteringActive is false when every category is enabled', () {
    final data = MosaicData();

    expect(data.isFilteringActive(FilterRange.list), isFalse);
    expect(data.isFilteringActive(FilterRange.search), isFalse);
  });

  test('isFilteringActive is scoped per filter range', () async {
    final data = MosaicData();

    await data.setFilterEnabled(ItemCategory.book, FilterRange.list, false);

    expect(data.isFilteringActive(FilterRange.list), isTrue);
    expect(data.isFilteringActive(FilterRange.search), isFalse);
  });

  test('getItemsWithStatus filters by status/category and sorts by date', () async {
    final data = MosaicData();
    data.allItems = [
      _item(
        status: ItemStatus.inProgress,
        category: ItemCategory.game,
        created: DateTime(2026, 1, 3),
      ),
      _item(
        status: ItemStatus.inProgress,
        category: ItemCategory.book,
        created: DateTime(2026, 1, 1),
      ),
      _item(
        status: ItemStatus.finished,
        category: ItemCategory.game,
        created: DateTime(2026, 1, 2),
      ),
    ];

    final inProgress = data.getItemsWithStatus(ItemStatus.inProgress);
    expect(inProgress.map((i) => i.itemCategory), [
      ItemCategory.book,
      ItemCategory.game,
    ]);

    await data.setItemOrder(ItemOrder.addedDesc);
    final descending = data.getItemsWithStatus(ItemStatus.inProgress);
    expect(descending.map((i) => i.itemCategory), [
      ItemCategory.game,
      ItemCategory.book,
    ]);

    await data.setFilterEnabled(ItemCategory.game, FilterRange.list, false);
    final booksOnly = data.getItemsWithStatus(ItemStatus.inProgress);
    expect(booksOnly.map((i) => i.itemCategory), [ItemCategory.book]);
  });

  test('updateDetailInfoIfNeeded fetches work + edition and persists the result', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'mosaic_detail_test_',
    );
    addTearDown(() async {
      await Database.instance.dispose();
      await tempDir.delete(recursive: true);
    });
    await Database.instance.init((_) {}, hivePath: tempDir.path);

    final work = OpenLibraryWork(
      title: 'The Lord of the Rings',
      description: 'An epic high-fantasy novel.',
    );
    final edition = OpenLibraryEdition(
      title: 'Fantastic Mr. Fox',
      publishers: ['Puffin'],
      contributions: ['Tony Ross (Illustrator)'],
    );
    final fakeService = _FakeOpenLibraryService(work: work, edition: edition);
    final data = MosaicData(openLibraryService: fakeService);

    final item = Item()
      ..apiId = '/works/OL27448W'
      ..itemCategory = ItemCategory.book
      ..needsDetailRequest = true
      ..openLibraryBook = OpenLibrarySearchDoc(
        key: '/works/OL27448W',
        editions: OpenLibraryEditions(
          docs: [OpenLibraryEditionsDoc(key: '/books/OL7353617M')],
        ),
      );

    await data.updateDetailInfoIfNeeded(item);

    expect(fakeService.requestedWorkOlids, ['OL27448W']);
    expect(fakeService.requestedEditionOlids, ['OL7353617M']);
    expect(item.openLibraryWork, same(work));
    expect(item.openLibraryEdition, same(edition));
    expect(item.needsDetailRequest, isFalse);

    final stored = Database.instance.get(item.id);
    expect(stored, isNotNull);
    expect(stored!.needsDetailRequest, isFalse);
    expect(stored.openLibraryWork?.title, 'The Lord of the Rings');
    expect(stored.openLibraryEdition?.contributions, [
      'Tony Ross (Illustrator)',
    ]);
    expect(stored.itemInfo['Contributors'], 'Tony Ross (Illustrator)');
  });
}
