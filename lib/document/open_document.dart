import 'package:flutter/foundation.dart';

import '../drawing/page_content.dart';
import '../drawing/zoom_pan.dart';
import '../pdf/pdf_pages.dart';
import 'document_source.dart';

/// A document open in PDF mode or split screen (a PDF or a PowerPoint): its
/// pages, the notes on the page in front, and how it is shown.
abstract class OpenDocument {
  String get path;

  /// The file's fingerprint: its notes are kept under it.
  String get id;
  String get name;
  DocumentSource get source;

  /// Its pages as pictures, within the memory budget.
  PdfPageImages get pages;

  /// The notes on the page in front (a PowerPoint's change with the slide).
  PageContent get content;
  ZoomPan get viewport;

  /// The view was saved last time (otherwise it is fitted when shown).
  bool get restoredView;

  /// Tells when [content] becomes another page's.
  Listenable get pageChanges;

  Future<void> flush();
  Future<void> close();
}
