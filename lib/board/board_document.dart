import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';

import '../drawing/page_content.dart';
import '../drawing/items.dart';
import '../drawing/zoom_pan.dart';
import 'page_background.dart';

/// Each item's saved text (see [BoardDocument.encodeItem]).
final Expando<String> _itemText = Expando('saved item');

/// One page of the board: what is drawn on it, how far it is zoomed and moved,
/// and the paper it is drawn on.
class BoardPage {
  BoardPage({
    PageContent? content,
    ZoomPan? viewport,
    PageBackground background = const PageBackground(),
  }) : content = content ?? PageContent(),
       viewport = viewport ?? ZoomPan(),
       background = PageBackgroundNotifier(background);

  final PageContent content;
  final ZoomPan viewport;
  final PageBackgroundNotifier background;

  Map<String, dynamic> toJson() =>
      _json([for (final item in content.items) item.toJson()]);

  Map<String, dynamic> _json(Object items) => {
    'view': {
      'scale': viewport.scale,
      'x': viewport.offset.dx,
      'y': viewport.offset.dy,
    },
    'items': items,
    'background': background.value.toJson(),
  };

  /// [version] is the board format the page was saved in.
  factory BoardPage.fromJson(
    Map<String, dynamic> json, {
    int version = BoardDocument.version,
  }) {
    // Version 1 (0.1–0.2) kept only ink, under "strokes".
    final view = json['view'], items = json['items'] ?? json['strokes'];
    if (view is! Map || items is! List) {
      throw FormatException('not a page: $json');
    }
    final scale = view['scale'], x = view['x'], y = view['y'];
    if (scale is! num || x is! num || y is! num) {
      throw FormatException('bad view: $view');
    }
    return BoardPage(
      content: PageContent([
        for (final i in items)
          _upgrade(
            BoardItem.fromJson(Map<String, dynamic>.from(i as Map)),
            version,
          ),
      ]),
      viewport: ZoomPan(
        scale: scale.toDouble(),
        offset: Offset(x.toDouble(), y.toDouble()),
      ),
      // Before format 4 every page was white and plain.
      background: PageBackground.fromJson(json['background']),
    );
  }

  /// Before format 3 the highlighter's see-through look (40.5%) was added when
  /// drawing; now each colour carries its own opacity.
  static BoardItem _upgrade(BoardItem item, int version) =>
      version < 3 && item is Stroke && item.kind == StrokeKind.highlighter
      ? item.copyWith(color: item.color.withValues(alpha: item.color.a * 0.405))
      : item;

  void dispose() {
    content.dispose();
    viewport.dispose();
    background.dispose();
  }
}

class _Signal extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// The pages of the main board and which one is showing.
///
/// Concept rules for the page button (bottom right):
///  * "If no page before, does nothing."
///  * "If no page after, makes a new one."
class BoardDocument extends ChangeNotifier {
  BoardDocument({List<BoardPage>? pages, int pageIndex = 0})
    : _pages = pages ?? [BoardPage()],
      _index = pageIndex {
    if (_pages.isEmpty) throw ArgumentError('a board has at least one page');
    _index = _index.clamp(0, _pages.length - 1);
    _pages.forEach(_watch);
  }

  static const String format = 'boarded-board';

  /// 2: pages hold all kinds of items ("items"); 1: only ink ("strokes").
  /// 3: colours carry their opacity (highlighter ink too); new shapes and tips.
  /// 4: each page has a background (colour and paper style).
  static const int version = 4;

  final List<BoardPage> _pages;
  int _index;
  final _Signal _edits = _Signal();

  int get pageCount => _pages.length;
  int get pageIndex => _index;
  BoardPage get currentPage => _pages[_index];
  BoardPage pageAt(int index) => _pages[index];

  /// Fires on anything worth saving: drawing, undo, zoom and moves, page changes.
  Listenable get edits => _edits;

  void _watch(BoardPage page) {
    page.content.addListener(_edits.ping);
    page.viewport.addListener(_edits.ping);
    page.background.addListener(_edits.ping);
  }

  void previousPage() {
    if (_index == 0) return;
    _index--;
    notifyListeners();
    _edits.ping();
  }

  void nextPage() {
    if (_index == _pages.length - 1) {
      // A new page is on the same paper as the page before it.
      final page = BoardPage(background: currentPage.background.value);
      _watch(page);
      _pages.add(page);
    }
    _index++;
    notifyListeners();
    _edits.ping();
  }

  /// "Use on every page": every page takes the current page's background.
  void useBackgroundOnEveryPage() {
    final background = currentPage.background.value;
    for (final page in _pages) {
      page.background.value = background;
    }
  }

  Map<String, dynamic> toJson() => _json([for (final p in _pages) p.toJson()]);

  Map<String, dynamic> _json(List<Object> pages) => {
    'format': format,
    'version': version,
    'pageIndex': _index,
    'pages': pages,
  };

  /// How many items have been turned into text so far (tests).
  @visibleForTesting
  static int debugItemsEncoded = 0;

  /// [item] as saved text. Items never change, so each is encoded once.
  static String encodeItem(BoardItem item) => _itemText[item] ??= () {
    debugItemsEncoded++;
    return jsonEncode(item.toJson());
  }();

  /// The board as text, exactly `jsonEncode(toJson())`, but made from each
  /// item's saved text: saving a big board again only encodes what is new.
  String encode() => encodeWithItems(
    (lists) => _json([
      for (var i = 0; i < _pages.length; i++) _pages[i]._json(lists[i]),
    ]),
    [for (final p in _pages) p.content.items],
  );

  factory BoardDocument.fromJson(Map<String, dynamic> json) {
    final pages = json['pages'], index = json['pageIndex'];
    if (json['format'] != format ||
        json['version'] is! int ||
        (json['version'] as int) > version ||
        pages is! List ||
        pages.isEmpty) {
      throw const FormatException(
        'not a Boarded board, or made by a newer version',
      );
    }
    return BoardDocument(
      pages: [
        for (final p in pages)
          BoardPage.fromJson(
            Map<String, dynamic>.from(p as Map),
            version: json['version'] as int,
          ),
      ],
      pageIndex: index is int ? index : 0,
    );
  }

  @override
  void dispose() {
    for (final p in _pages) {
      p.dispose();
    }
    _edits.dispose();
    super.dispose();
  }
}

/// `jsonEncode` of what [build] makes, where [build] puts the stand-in it is
/// given for each of [lists] where those items go. Each item's text is made
/// once and reused ([BoardDocument.encodeItem]), so saving again is quick.
String encodeWithItems(
  Object Function(List<String> lists) build,
  List<List<BoardItem>> lists,
) {
  final marks = [for (var i = 0; i < lists.length; i++) '\u0000items$i\u0000'];
  final head = jsonEncode(build(marks));
  final out = StringBuffer();
  var from = 0;
  for (var i = 0; i < lists.length; i++) {
    final mark = jsonEncode(marks[i]);
    final at = head.indexOf(mark, from);
    out
      ..write(head.substring(from, at))
      ..write('[');
    var first = true;
    for (final item in lists[i]) {
      if (!first) out.write(',');
      out.write(BoardDocument.encodeItem(item));
      first = false;
    }
    out.write(']');
    from = at + mark.length;
  }
  out.write(head.substring(from));
  return out.toString();
}
