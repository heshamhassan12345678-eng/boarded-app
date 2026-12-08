import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../board/board_document.dart';
import '../drawing/items.dart';
import '../drawing/page_content.dart';
import '../drawing/zoom_pan.dart';
import 'device_memory.dart';
import 'pdf_layout.dart';
import 'pdf_notes_store.dart';
import 'pdf_pages.dart';
import '../document/document_source.dart';
import '../document/open_document.dart';

/// One open PDF: its pages, and the notes written on it, saved a second after each
/// change and when it is closed (one notes file per PDF).
class PdfSession implements OpenDocument {
  PdfSession._({
    required this.path,
    required this.id,
    required this.source,
    required this.content,
    required this.viewport,
    required this.restoredView,
    required this._notes,
    required this._hadNotes,
    required PdfBudget budget,
  }) : layout = PdfLayout(source.pageSizes),
       pages = PdfPageImages(
         source,
         budgetBytes: budget.bytes,
         maxFullWidth: budget.maxFullWidth,
       ) {
    content.addListener(_changed);
  }

  static Future<PdfSession> open(
    String path, {
    required DocumentOpener opener,
    required PdfNotesStore notes,
    PdfBudget budget = PdfBudget.unknown,
  }) async {
    final id = await pdfFingerprint(path);
    final source = await opener(path);
    List<BoardItem> items = const [];
    final limits = PdfViewLimits(PdfLayout(source.pageSizes));
    ZoomPan? view;
    Map<String, dynamic>? saved;
    try {
      saved = await notes.load(id);
      if (saved != null && saved['format'] == format) {
        items = [
          for (final i in saved['items'] as List)
            BoardItem.fromJson(Map<String, dynamic>.from(i as Map)),
        ];
        final v = saved['view'];
        if (v is Map && v['scale'] is num && v['x'] is num && v['y'] is num) {
          view = ZoomPan(
            limits: limits,
            scale: (v['scale'] as num).toDouble(),
            offset: Offset(
              (v['x'] as num).toDouble(),
              (v['y'] as num).toDouble(),
            ),
          );
        }
      }
    } catch (_) {
      items = const []; // unreadable notes: start clean, keep the file
      saved = null;
    }
    return PdfSession._(
      path: path,
      id: id,
      source: source,
      content: PageContent(items),
      viewport: view ?? ZoomPan(limits: limits),
      restoredView: view != null,
      notes: notes,
      hadNotes: saved != null,
      budget: budget,
    );
  }

  static const String format = 'boarded-pdf-notes';

  @override
  final String path;
  @override
  final String id;
  @override
  final DocumentSource source;
  final PdfLayout layout;
  @override
  final PdfPageImages pages;
  @override
  final PageContent content;
  @override
  final ZoomPan viewport;

  /// The view was saved last time (otherwise the pane fits the page width).
  @override
  final bool restoredView;

  final PdfNotesStore _notes;
  bool _hadNotes;
  bool _dirty = false;
  Timer? _timer;

  /// A PDF's notes are one page: they never change places.
  @override
  Listenable get pageChanges => const _Never();

  @override
  String get name {
    final slash = path.replaceAll('\\', '/').lastIndexOf('/');
    return path.substring(slash + 1);
  }

  void _changed() {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 1), flush);
  }

  Map<String, dynamic> toJson() =>
      _json([for (final i in content.items) i.toJson()]);

  /// The notes as text, exactly `jsonEncode(toJson())`, made from each item's
  /// saved text (see [encodeWithItems]).
  String encode() =>
      encodeWithItems((lists) => _json(lists.single), [content.items]);

  Map<String, dynamic> _json(Object items) => {
    'format': format,
    'version': BoardDocument.version,
    'name': name,
    'items': items,
    'view': {
      'scale': viewport.scale,
      'x': viewport.offset.dx,
      'y': viewport.offset.dy,
    },
  };

  /// Saves now if anything was written (a PDF never written on gets no file).
  @override
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_dirty && !_hadNotes) return;
    _dirty = false;
    _hadNotes = true;
    await _notes.saveText(id, encode());
  }

  /// Saves (with the view, so it reopens where it was left) and lets go.
  @override
  Future<void> close() async {
    content.removeListener(_changed);
    if (_hadNotes || _dirty || content.items.isNotEmpty) {
      _dirty = true;
      await flush();
    }
    pages.dispose();
    content.dispose();
    viewport.dispose();
    await source.dispose();
  }
}

class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}
