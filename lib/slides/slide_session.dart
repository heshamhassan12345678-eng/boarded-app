import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../board/board_document.dart';
import '../document/document_source.dart';
import '../document/open_document.dart';
import '../drawing/items.dart';
import '../drawing/page_content.dart';
import '../drawing/zoom_pan.dart';
import '../pdf/device_memory.dart';
import '../pdf/pdf_notes_store.dart';
import '../pdf/pdf_pages.dart';

/// One open PowerPoint: one slide in front at a time, each with its own notes
/// and undo, saved a second after each change and when it is closed (one notes
/// file per presentation, by its fingerprint).
class SlideSession extends ChangeNotifier implements OpenDocument {
  SlideSession._({
    required this.path,
    required this.id,
    required this.source,
    required this._slides,
    required this._beyond,
    required this._current,
    required this.restoredView,
    required this._notes,
    required this._hadNotes,
    required PdfBudget budget,
  }) : pages = PdfPageImages(
         source,
         budgetBytes: budget.bytes,
         maxFullWidth: budget.maxFullWidth,
       ),
       viewport = ZoomPan(
         limits: SlideViewLimits(
           source.pageSizes.isEmpty
               ? const Size(960, 540)
               : source.pageSizes.first,
         ),
       ) {
    for (final s in _slides) {
      s.addListener(_changed);
    }
  }

  static const String format = 'boarded-slide-notes';

  static Future<SlideSession> open(
    String path, {
    required DocumentOpener opener,
    required PdfNotesStore notes,
    PdfBudget budget = PdfBudget.unknown,
  }) async {
    final id = await pdfFingerprint(path);
    final source = await opener(path);
    final count = source.pageSizes.length;
    var lists = const <Object?>[];
    var current = 0;
    Map<String, dynamic>? saved;
    try {
      saved = await notes.load(id);
      if (saved != null && saved['format'] == format) {
        lists = (saved['slides'] as List?) ?? const [];
        current = (saved['current'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {
      saved = null; // unreadable notes: start clean, keep the file
    }
    List<BoardItem> itemsOf(Object? list) {
      try {
        return [
          for (final i in (list as List?) ?? const [])
            BoardItem.fromJson(Map<String, dynamic>.from(i as Map)),
        ];
      } catch (_) {
        return const [];
      }
    }

    return SlideSession._(
      path: path,
      id: id,
      source: source,
      slides: [
        for (var i = 0; i < count; i++)
          PageContent(i < lists.length ? itemsOf(lists[i]) : const []),
      ],
      // Notes of slides the file no longer has are written back as they were.
      beyond: lists.length > count ? lists.sublist(count) : const [],
      current: count == 0 ? 0 : current.clamp(0, count - 1),
      restoredView: false,
      notes: notes,
      hadNotes: saved != null,
      budget: budget,
    );
  }

  @override
  final String path;
  @override
  final String id;
  @override
  final DocumentSource source;
  @override
  final PdfPageImages pages;
  @override
  final ZoomPan viewport;

  /// Slides always open fitted.
  @override
  final bool restoredView;

  final List<PageContent> _slides;
  final List<Object?> _beyond;
  final PdfNotesStore _notes;
  bool _hadNotes;
  bool _dirty = false;
  Timer? _timer;
  int _current;

  @override
  String get name {
    final slash = path.replaceAll('\\', '/').lastIndexOf('/');
    return path.substring(slash + 1);
  }

  /// Where the slide lies, in page units (1000 wide).
  Rect get slideRect => (viewport.limits! as SlideViewLimits).slideRect;

  /// The slide in front, from 0.
  int get current => _current;
  int get count => _slides.length;

  @override
  PageContent get content => _slides[_current];

  @override
  Listenable get pageChanges => this;

  /// The slide shown before this one (PowerPoint's "last slide viewed").
  int? get lastViewed => _lastViewed;
  int? _lastViewed;

  /// Shows slide [index] (kept within the deck), fitted.
  void goTo(int index) {
    if (_slides.isEmpty) return;
    final next = index.clamp(0, _slides.length - 1);
    if (next == _current) return;
    _lastViewed = _current;
    _current = next;
    fit();
    notifyListeners();
    _changed(); // which slide was in front is saved too
  }

  /// The slide fitted to its pane, in the middle.
  void fit() => viewport.setView(0, Offset.zero);

  void _changed() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 1), flush);
  }

  /// The notes as text: every slide's items, and the slide in front.
  String encode() => encodeWithItems(
    (lists) => {
      'format': format,
      'version': BoardDocument.version,
      'name': name,
      'current': _current,
      'slides': [...lists, ..._beyond],
    },
    [for (final s in _slides) s.items],
  );

  /// Saves now if anything was written (a deck never written on gets no file).
  @override
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_dirty && !_hadNotes) return;
    if (!_hadNotes && _slides.every((s) => s.items.isEmpty)) {
      _dirty = false;
      return; // only slides were turned: nothing to keep
    }
    _dirty = false;
    _hadNotes = true;
    await _notes.saveText(id, encode());
  }

  @override
  Future<void> close() async {
    for (final s in _slides) {
      s.removeListener(_changed);
    }
    if (_dirty) await flush();
    pages.dispose();
    for (final s in _slides) {
      s.dispose();
    }
    viewport.dispose();
    await source.dispose();
    dispose();
  }
}

/// How a slide is shown: as big as its pane allows, edge to edge, centred,
/// and never zoomed in or out.
class SlideViewLimits extends ViewLimits {
  /// For slides of [points] (their size in points): the slide lies in page
  /// units 1000 wide, like a PDF page.
  SlideViewLimits(Size points)
    : slideRect = Rect.fromLTWH(
        0,
        0,
        1000,
        points.width <= 0 ? 562.5 : 1000 * points.height / points.width,
      );

  final Rect slideRect;

  /// The slide as big as its part of the screen allows, edge to edge.
  double _fit(Size pane) => math.max(
    0.01,
    math.min(pane.width / slideRect.width, pane.height / slideRect.height),
  );

  // No zooming: the slide always fills its part of the screen.
  @override
  double minScale(Size pane) => _fit(pane);

  @override
  double maxScale(Size pane) => _fit(pane);

  @override
  Offset fix(double scale, Offset offset, Size pane) {
    double axis(double at, double size, double room) {
      final shown = size * scale;
      if (shown <= room) return (room - shown) / 2;
      return at.clamp(room - shown, 0.0);
    }

    return Offset(
      axis(offset.dx, slideRect.width, pane.width),
      axis(offset.dy, slideRect.height, pane.height),
    );
  }
}
