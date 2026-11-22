import 'package:material_ui/material_ui.dart';
import 'package:mosaic/models/app_theme_preference.dart';
import 'package:mosaic/models/item.dart';
import 'package:mosaic/screens/filters.dart';
import 'package:mosaic/services/database.dart';
import 'package:mosaic/services/igdb_service.dart';
import 'package:mosaic/services/open_library_service.dart';
import 'package:mosaic/services/preferences.dart';
import 'package:mosaic/styles/app_styles.dart';

class MosaicData extends ChangeNotifier {
  MosaicData({IgdbService? igdbService, OpenLibraryService? openLibraryService})
    : _igdbService = igdbService ?? IgdbService(),
      _openLibraryService = openLibraryService ?? OpenLibraryService();

  final IgdbService _igdbService;
  final OpenLibraryService _openLibraryService;

  List<Item> searchResults = [];
  List<Item> allItems = [];

  bool searching = false;
  String? searchError;
  AppThemePreference appThemePreference = AppThemePreference.device;
  Brightness? _appliedBrightness;
  bool navBarLabelsEnabled = false;

  Future<void> init() async {
    await Database.instance.init(onData);
    navBarLabelsEnabled = Preferences.instance.getNavBarLabelsEnabled();
  }

  void onData(void event) {
    readItems();
  }

  Future<void> readItems() async {
    allItems.clear();
    allItems = await Database.instance.getAllItems();
    notifyListeners();
  }

  Future<void> search(String str) async {
    final query = str.trim();
    if (query.isEmpty) {
      searchResults.clear();
      searchError = null;
      notifyListeners();
      return;
    }

    List<Item> totalResults = [];

    searching = true;
    searchError = null;
    notifyListeners();

    List<Item> gameResults = [];
    List<Item> bookResults = [];

    if (getFilterEnabled(ItemCategory.game, FilterRange.search)) {
      try {
        gameResults = await _igdbService.search(query);
      } catch (e) {
        debugPrint("[Search] IGDB search failed: $e");
        searchError = "Couldn't reach IGDB.";
      }
    }

    if (getFilterEnabled(ItemCategory.book, FilterRange.search)) {
      try {
        bookResults = await _openLibraryService.search(query);
      } catch (e) {
        debugPrint("[Search] Open Library search failed: $e");
        searchError = searchError == null
            ? "Couldn't reach Open Library."
            : "Couldn't reach IGDB or Open Library.";
      }
    }

    int maxIndex = gameResults.length;
    if (maxIndex < bookResults.length) {
      maxIndex = bookResults.length;
    }

    for (int i = 0; i < maxIndex; i++) {
      if (i < gameResults.length) {
        totalResults.add(gameResults[i]);
      }
      if (i < bookResults.length) {
        totalResults.add(bookResults[i]);
      }
    }

    for (var result in totalResults) {
      result.isAdded = await Database.instance.isApiIdAdded(result);
    }

    searchResults = totalResults;

    searching = false;
    notifyListeners();
  }

  void clearSearchResults() {
    searchResults.clear();
    searchError = null;
  }

  Future<void> addOrUpdateItem(Item item, {ItemStatus? status}) async {
    if (status != null) {
      item.itemStatus = status;
    }
    await Database.instance.write(item);
    item.isAdded = true;
    notifyListeners();
  }

  Future<void> deleteItemApiId(Item item) async {
    await Database.instance.deleteItemApiId(item);
    item.isAdded = false;
    notifyListeners();
  }

  List<Item> getItemsWithStatus(ItemStatus status) {
    List<ItemCategory> categoriesToShow = [];
    if (getFilterEnabled(ItemCategory.game, FilterRange.list)) {
      categoriesToShow.add(ItemCategory.game);
    }
    if (getFilterEnabled(ItemCategory.book, FilterRange.list)) {
      categoriesToShow.add(ItemCategory.book);
    }

    var items = allItems
        .where(
          (i) =>
              i.itemStatus == status &&
              categoriesToShow.contains(i.itemCategory),
        )
        .toList();
    items.sort((a, b) {
      ItemOrder order = getItemOrder();
      switch (order) {
        case ItemOrder.addedAsc:
          return a.dateTimeCreated.compareTo(b.dateTimeCreated);
        case ItemOrder.addedDesc:
          return b.dateTimeCreated.compareTo(a.dateTimeCreated);
        case ItemOrder.modifiedAsc:
          return a.dateTimeModified.compareTo(b.dateTimeModified);
        case ItemOrder.modifiedDesc:
          return b.dateTimeModified.compareTo(a.dateTimeModified);
      }
    });
    return items;
  }

  // removeItem(int id) async {
  //   await Database.instance.delete(id);
  // }

  Item? getItem(int id) {
    return Database.instance.get(id);
  }

  Future<void> updateDetailInfoIfNeeded(Item item) async {
    if (!item.needsDetailRequest) return;
    if (item.itemCategory != ItemCategory.book) return;

    final book = item.openLibraryBook;
    final workKey = book?.key;

    try {
      if (workKey != null) {
        var workOlid = workKey.replaceAll("/works/", "");
        var workDetails = await _openLibraryService.getWorkDetails(workOlid);
        if (workDetails != null) {
          item.openLibraryWork = workDetails;
        }

        var editionKey = book?.editions?.docs?.firstOrNull?.key;
        if (editionKey != null) {
          var editionOlid = editionKey.replaceAll("/books/", "");
          var editionDetails = await _openLibraryService.getEditionDetails(
            editionOlid,
          );
          if (editionDetails != null) {
            item.openLibraryEdition = editionDetails;
          }
        }
      }
    } catch (e) {
      debugPrint("[Detail] Failed to load details for ${item.apiId}: $e");
    }

    // One attempt per item: ItemDetail calls this from build(), so leaving the
    // flag set after a failure would retry on every rebuild. There is no retry
    // UI yet.
    item.needsDetailRequest = false;
    try {
      await addOrUpdateItem(item);
    } catch (e) {
      debugPrint("[Detail] Failed to persist details for ${item.apiId}: $e");
    }
  }

  Future<void> updateItemStatus(Item item, ItemStatus status) async {
    item.itemStatus = status;
    item.dateTimeModified = DateTime.timestamp();
    await addOrUpdateItem(item);
  }

  Future<void> updateItemModifiedDate(Item item) async {
    item.dateTimeModified = DateTime.timestamp();
    await addOrUpdateItem(item);
  }

  bool getCategoryEnabled(ItemCategory category) {
    return Preferences.instance.getCategoryEnabled(category);
  }

  Future<bool> setCategoryEnabled(ItemCategory category, bool value) async {
    bool result = await Preferences.instance.setCategoryEnabled(
      category,
      value,
    );
    if (result) {
      notifyListeners();
    }
    return result;
  }

  bool getFilterEnabled(ItemCategory category, FilterRange filterRange) {
    return Preferences.instance.getFilterEnabled(category, filterRange);
  }

  Future<bool> setFilterEnabled(
    ItemCategory category,
    FilterRange filterRange,
    bool value,
  ) async {
    bool result = await Preferences.instance.setFilterEnabled(
      category,
      filterRange,
      value,
    );
    if (result) {
      notifyListeners();
    }
    return result;
  }

  /// True when at least one category is disabled for [filterRange], meaning
  /// the list/search is actively filtering. Used to highlight the filter icon.
  bool isFilteringActive(FilterRange filterRange) {
    for (var category in ItemCategory.values) {
      if (!getFilterEnabled(category, filterRange)) return true;
    }
    return false;
  }

  ItemOrder getItemOrder() {
    return Preferences.instance.getItemOrder();
  }

  Future<bool> setItemOrder(ItemOrder itemOrder) async {
    bool result = await Preferences.instance.setItemOrder(itemOrder);
    if (result) {
      notifyListeners();
    }
    return result;
  }

  ThemeMode getThemeMode() {
    return appThemePreference.themeMode;
  }

  AppThemePreference getAppThemePreference() {
    return appThemePreference;
  }

  void initAppThemePreference(Brightness deviceBrightness) {
    appThemePreference = Preferences.instance.getAppThemePreference();
    final resolvedBrightness = appThemePreference.resolveBrightness(
      deviceBrightness,
    );
    AppStyles.applyBrightness(resolvedBrightness);
    _appliedBrightness = resolvedBrightness;
    notifyListeners();
  }

  void syncDeviceBrightness(Brightness deviceBrightness) {
    if (appThemePreference != AppThemePreference.device) {
      return;
    }

    if (_appliedBrightness == deviceBrightness) {
      return;
    }

    AppStyles.applyBrightness(deviceBrightness);
    _appliedBrightness = deviceBrightness;
    notifyListeners();
  }

  Future<bool> setAppThemePreference(
    AppThemePreference preference,
    Brightness deviceBrightness,
  ) async {
    bool result = await Preferences.instance.setAppThemePreference(preference);
    if (!result) {
      return false;
    }

    appThemePreference = preference;
    final resolvedBrightness = preference.resolveBrightness(deviceBrightness);
    AppStyles.applyBrightness(resolvedBrightness);
    _appliedBrightness = resolvedBrightness;
    notifyListeners();
    return true;
  }

  Future<bool> setNavBarLabelsEnabled(bool value) async {
    bool result = await Preferences.instance.setNavBarLabelsEnabled(value);
    if (result) {
      navBarLabelsEnabled = value;
      notifyListeners();
    }
    return result;
  }
}
