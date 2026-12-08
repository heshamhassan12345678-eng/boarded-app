import 'dart:ui' as ui;

import '../pdf/pdf_source.dart';

/// An open document (a PDF, or a PowerPoint's slides): its page sizes, and
/// pages drawn as pictures on request.
abstract class DocumentSource {
  /// Each page's size in points (1/72 inch), in order.
  List<ui.Size> get pageSizes;

  /// Page [index] drawn [pixelWidth] pixels wide, on white; with [part] (in
  /// fractions of the page, 0..1), only that part of the page drawn that big.
  Future<ui.Image> renderPage(int index, int pixelWidth, {ui.Rect? part});

  Future<void> dispose();
}

/// Opens the document at a path (tests use their own).
typedef DocumentOpener = Future<DocumentSource> Function(String path);

/// What kind of document a file is.
enum DocumentKind { pdf, slides, oldPowerPoint }

/// The file name endings Boarded lists and opens (`.ppt` only to explain it).
const documentExtensions = ['pdf', 'pptx', 'ppsx', 'potx', 'pptm', 'ppt'];

/// The kind of the document at [path], from its extension (any case); null
/// for anything else.
DocumentKind? documentKindOf(String path) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  return switch (name.substring(dot + 1).toLowerCase()) {
    'pdf' => DocumentKind.pdf,
    'pptx' || 'ppsx' || 'potx' || 'pptm' => DocumentKind.slides,
    'ppt' => DocumentKind.oldPowerPoint,
    _ => null,
  };
}

/// An old binary PowerPoint (.ppt): Boarded reads only .pptx and its kin.
class OldPowerPointException implements Exception {
  const OldPowerPointException();

  String get message =>
      'This is an old PowerPoint file (.ppt). Open it in PowerPoint and save '
      'it as .pptx.';

  @override
  String toString() => message;
}

/// Opens a PDF or a PowerPoint by its kind.
Future<DocumentSource> openDocument(String path) async =>
    switch (documentKindOf(path)) {
      DocumentKind.pdf => openPdfFile(path),
      // Boarded's own slide reader comes in the next steps of this release.
      DocumentKind.slides => throw UnimplementedError('slides: $path'),
      DocumentKind.oldPowerPoint => throw const OldPowerPointException(),
      null => throw ArgumentError.value(path, 'path', 'not a document'),
    };
