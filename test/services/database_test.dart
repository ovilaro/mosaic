import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mosaic/models/item.dart';
import 'package:mosaic/services/database.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    // The Database is a singleton shared by all tests in this isolate.
    await Database.instance.dispose();
    tempDir = await Directory.systemTemp.createTemp('mosaic_db_test_');
  });

  tearDown(() async {
    await Database.instance.dispose();
    await tempDir.delete(recursive: true);
  });

  Future<void> initDb() =>
      Database.instance.init((_) {}, hivePath: tempDir.path);

  test('write assigns and persists the Hive key as the item id', () async {
    await initDb();
    final item = Item()
      ..apiId = '/games/1'
      ..itemCategory = ItemCategory.game;

    await Database.instance.write(item);

    expect(item.id, greaterThanOrEqualTo(0));
    final stored = Database.instance.get(item.id);
    expect(stored, isNotNull);
    expect(stored!.id, item.id);
    expect(stored.apiId, '/games/1');
  });

  test('getAllItems stamps the box key onto every item', () async {
    await initDb();
    final item = Item()..apiId = '/games/2';
    await Database.instance.write(item);

    final all = await Database.instance.getAllItems();

    expect(all, hasLength(1));
    expect(all.single.id, item.id);
  });

  test('deleteItemApiId only deletes the matching category', () async {
    await initDb();
    final game = Item()
      ..apiId = '/shared'
      ..itemCategory = ItemCategory.game;
    final book = Item()
      ..apiId = '/shared'
      ..itemCategory = ItemCategory.book;
    await Database.instance.write(game);
    await Database.instance.write(book);

    await Database.instance.deleteItemApiId(game);

    expect(await Database.instance.isApiIdAdded(game), isFalse);
    expect(await Database.instance.isApiIdAdded(book), isTrue);
  });

  test('dispose() then init() reopens the box without re-registering adapters', () async {
    await initDb();
    await Database.instance.dispose();

    // Regression: init() used to call Hive.registerAdapters() again, which
    // throws once an adapter is already registered for the isolate.
    await initDb();

    expect(Database.instance.itemsBox.isOpen, isTrue);
  });

  test('dispose() is safe to call twice and on an uninitialized database', () async {
    await Database.instance.dispose();
    await initDb();
    await Database.instance.dispose();
    await Database.instance.dispose();
  });
}
