import 'package:flutter_svg/svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mosaic/models/igdb/igdb_game.dart';
import 'package:mosaic/models/open_library/open_library_edition.dart';
import 'package:mosaic/models/open_library/open_library_search.dart';
import 'package:mosaic/models/open_library/open_library_work.dart';

enum ItemCategory { game, book }

enum ItemStatus { notStarted, inProgress, finished }

enum ItemOrder { addedAsc, addedDesc, modifiedAsc, modifiedDesc }

class Item {
  int id = -1;

  IgdbGame? igdbGame;

  OpenLibrarySearchDoc? openLibraryBook;
  OpenLibraryWork? openLibraryWork;
  OpenLibraryEdition? openLibraryEdition;

  String apiId = "";

  ItemCategory itemCategory = ItemCategory.game;

  ItemStatus itemStatus = ItemStatus.notStarted;

  bool needsDetailRequest = false;

  DateTime dateTimeCreated = DateTime.timestamp();
  DateTime dateTimeModified = DateTime.timestamp();

  bool isAdded = false;

  static IconData getCategoryIcon(ItemCategory itemCategory) {
    switch (itemCategory) {
      case ItemCategory.game:
        return Symbols.videogame_asset;
      case ItemCategory.book:
        return Symbols.book_2;
    }
  }

  static String getCategoryString(ItemCategory itemCategory) {
    switch (itemCategory) {
      case ItemCategory.game:
        return "Games";
      case ItemCategory.book:
        return "Books";
    }
  }

  static Widget getOrderIcon(ItemOrder itemOrder, {Color? color}) {
    ColorFilter? colorFilter;
    if (color != null) {
      colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    }

    switch (itemOrder) {
      case ItemOrder.addedAsc:
        return SvgPicture.asset(
          "assets/icons/sort-calendar-ascending.svg",
          colorFilter: colorFilter,
        );
      case ItemOrder.addedDesc:
        return SvgPicture.asset(
          "assets/icons/sort-calendar-descending.svg",
          colorFilter: colorFilter,
        );
      case ItemOrder.modifiedAsc:
        return SvgPicture.asset(
          "assets/icons/sort-clock-ascending-outline.svg",
          colorFilter: colorFilter,
        );
      case ItemOrder.modifiedDesc:
        return SvgPicture.asset(
          "assets/icons/sort-clock-descending-outline.svg",
          colorFilter: colorFilter,
        );
    }
  }

  static String getOrderString(ItemOrder itemOrder) {
    switch (itemOrder) {
      case ItemOrder.addedAsc:
        return "Sort by date added ascending";
      case ItemOrder.addedDesc:
        return "Sort by date added descending";
      case ItemOrder.modifiedAsc:
        return "Sort by date modified ascending";
      case ItemOrder.modifiedDesc:
        return "Sort by date modified descending";
    }
  }

  String get name {
    var nullStr = "no title";

    if (igdbGame != null) {
      return igdbGame!.name ?? nullStr;
    }

    if (openLibraryBook != null) {
      var edition = openLibraryBook!.editions?.docs?.firstOrNull;
      if (edition != null) {
        var str = "";
        if (edition.title != null) {
          str += edition.title!;
        }
        if (edition.subtitle != null) {
          str += ": ${edition.subtitle!}";
        }
        return str.isEmpty ? nullStr : str;
      }

      return openLibraryBook!.title ?? nullStr;
    }

    return nullStr;
  }

  String get shortDesc {
    if (igdbGame != null) {
      var str = "";

      if (igdbGame!.gameType != null) {
        str += " ${igdbGame!.gameType!.type!}";
      }

      if (igdbGame!.firstReleaseDate != null) {
        var releaseDate = DateTime.fromMillisecondsSinceEpoch(
          igdbGame!.firstReleaseDate! * 1000,
        );
        str += " (${releaseDate.year})";
      }

      return str;
    }

    if (openLibraryBook != null) {
      var str = "";

      var edition = openLibraryBook!.editions?.docs?.firstOrNull;
      if (edition != null) {
        if (edition.authorName != null) {
          for (var author in edition.authorName!) {
            str += " $author,";
          }
        }
        if (edition.publishDate != null) {
          str +=
              " (${edition.publishDate!.firstOrNull ?? "no publication date"})";
        }
        return str;
      }

      if (openLibraryBook!.authorName != null) {
        for (var author in openLibraryBook!.authorName!) {
          str += " $author,";
        }
      }
      str += " (${openLibraryBook!.firstPublishYear ?? "no publication date"})";

      return str;
    }

    return "no short description";
  }

  String? get thumb {
    if (igdbGame != null) {
      if (igdbGame!.cover != null) {
        var fullUrl = "https:${igdbGame!.cover!.url}";
        return fullUrl.replaceFirst("thumb", "thumb_2x");
      }
    }

    if (openLibraryBook != null) {
      var edition = openLibraryBook!.editions?.docs?.firstOrNull;
      if (edition != null) {
        if (edition.key != null) {
          var editionOlid = edition.key!.replaceAll("/books/", "");
          return "https://covers.openlibrary.org/b/olid/$editionOlid-S.jpg?default=false";
        }
      }
      if (openLibraryBook!.key != null) {
        var workOlid = openLibraryBook!.key!.replaceAll("/works/", "");
        return "https://covers.openlibrary.org/b/olid/$workOlid-S.jpg?default=false";
      }
    }

    return null;
  }

  String? get coverBig {
    if (igdbGame != null) {
      if (igdbGame!.cover != null) {
        var fullUrl = "https:${igdbGame!.cover!.url}";
        return fullUrl.replaceFirst("thumb", "cover_big_2x");
      }
    }

    if (openLibraryBook != null) {
      var edition = openLibraryBook!.editions?.docs?.firstOrNull;
      if (edition != null) {
        if (edition.key != null) {
          var editionOlid = edition.key!.replaceAll("/books/", "");
          return "https://covers.openlibrary.org/b/olid/$editionOlid-L.jpg?default=false";
        }
      }
      if (openLibraryBook!.key != null) {
        var workOlid = openLibraryBook!.key!.replaceAll("/works/", "");
        return "https://covers.openlibrary.org/b/olid/$workOlid-L.jpg?default=false";
      }
    }

    return null;
  }

  String? get summary {
    if (igdbGame != null) {
      if (igdbGame!.summary != null) {
        return igdbGame!.summary;
      }
    }

    if (openLibraryWork != null) {
      return openLibraryWork!.description;
    }

    return null;
  }

  Map<String, String> get storyInfo {
    Map<String, String> map = {};

    if (igdbGame != null) {
      if (igdbGame!.storyline != null) {
        map["Storyline"] = igdbGame!.storyline!;
      }
    }

    if (openLibraryWork != null) {
      if (openLibraryWork!.excerpts != null) {
        final counts = <String, int>{};
        for (var e in openLibraryWork!.excerpts!) {
          final text = e.excerpt;
          if (text == null || text.trim().isEmpty) continue;

          final comment = e.comment?.trim();
          final base = (comment == null || comment.isEmpty)
              ? "Excerpt"
              : comment;
          final n = (counts[base] ?? 0) + 1;
          counts[base] = n;

          map[n == 1 ? base : "$base $n"] = text;
        }
      }
      if (openLibraryWork!.firstSentence != null) {
        OpenLibraryCreated fs = openLibraryWork!.firstSentence!;
        map["First sentence"] = fs.value!;
      }
    }

    if (openLibraryBook != null) {
      if (openLibraryBook!.subject != null &&
          openLibraryBook!.subject!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < openLibraryBook!.subject!.length; i++) {
          var s = openLibraryBook!.subject![i];
          if (i > 0) {
            str += ", ";
          }
          str += s;
        }
        map["Subjects"] = str;
      }
    }

    return map;
  }

  Map<String, String> get itemInfo {
    Map<String, String> map = {};

    if (igdbGame != null) {
      if (igdbGame!.platforms != null && igdbGame!.platforms!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < igdbGame!.platforms!.length; i++) {
          var info = igdbGame!.platforms![i];
          if (i > 0) {
            str += "\n";
          }
          str += info.name!;
        }
        map["Platforms"] = str;
      }
      if (igdbGame!.gameModes != null && igdbGame!.gameModes!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < igdbGame!.gameModes!.length; i++) {
          var info = igdbGame!.gameModes![i];
          if (i > 0) {
            str += "\n";
          }
          str += info.name!;
        }
        map["Game modes"] = str;
      }
      if (igdbGame!.genres != null && igdbGame!.genres!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < igdbGame!.genres!.length; i++) {
          var info = igdbGame!.genres![i];
          if (i > 0) {
            str += "\n";
          }
          str += info.name!;
        }
        map["Genres"] = str;
      }
      if (igdbGame!.themes != null && igdbGame!.themes!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < igdbGame!.themes!.length; i++) {
          var info = igdbGame!.themes![i];
          if (i > 0) {
            str += "\n";
          }
          str += info.name!;
        }
        map["Themes"] = str;
      }
    }

    if (openLibraryEdition != null) {
      if (openLibraryEdition!.publishers != null &&
          openLibraryEdition!.publishers!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < openLibraryEdition!.publishers!.length; i++) {
          var p = openLibraryEdition!.publishers![i];
          if (i > 0) {
            str += ", ";
          }
          str += p;
        }
        map["Publishers"] = str;
      }
      if (openLibraryEdition!.contributors != null) {
        for (var i = 0; i < openLibraryEdition!.contributors!.length; i++) {
          OpenLibraryEditionContributor c =
              openLibraryEdition!.contributors![i];
          map[c.role!] = c.name!;
        }
      }
      if (openLibraryEdition!.physicalFormat != null) {
        map["Format"] = openLibraryEdition!.physicalFormat!;
      }
      if (openLibraryEdition!.contributions != null &&
          openLibraryEdition!.contributions!.isNotEmpty) {
        map["Contributors"] = openLibraryEdition!.contributions!.join(", ");
      }
    }

    if (openLibraryBook != null) {
      var edition = openLibraryBook!.editions?.docs?.firstOrNull;
      if (edition != null) {
        if (edition.isbn != null && edition.isbn!.isNotEmpty) {
          String str = "";
          for (var i = 0; i < edition.isbn!.length; i++) {
            var isbn = edition.isbn![i];
            if (i > 0) {
              str += ", ";
            }
            str += isbn;
          }
          map["ISBN"] = str;
        }
      }
      if (openLibraryBook!.title != null) {
        map["Original title"] = openLibraryBook!.title!;
      }
      if (openLibraryBook!.firstPublishYear != null) {
        map["First publication"] = openLibraryBook!.firstPublishYear.toString();
      }
      if (openLibraryBook!.numberOfPagesMedian != null) {
        map["Pages"] = openLibraryBook!.numberOfPagesMedian.toString();
      }
      if (openLibraryBook!.place != null &&
          openLibraryBook!.place!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < openLibraryBook!.place!.length; i++) {
          var p = openLibraryBook!.place![i];
          if (i > 0) {
            str += ", ";
          }
          str += p;
        }
        map["Places"] = str;
      }
      if (openLibraryBook!.person != null &&
          openLibraryBook!.person!.isNotEmpty) {
        String str = "";
        for (var i = 0; i < openLibraryBook!.person!.length; i++) {
          var p = openLibraryBook!.person![i];
          if (i > 0) {
            str += ", ";
          }
          str += p;
        }
        map["Characters"] = str;
      }
    }

    if (openLibraryWork != null) {}

    return map;
  }
}
