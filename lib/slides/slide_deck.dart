import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../document/document_source.dart';
import 'pptx_parser.dart';
import 'slide_images.dart';
import 'slide_model.dart';
import 'slide_painter.dart';
import 'slide_text.dart';

/// A PowerPoint read by Boarded: each slide a page, drawn on request.
class SlideDeck implements DocumentSource {
  SlideDeck.of(
    this.deck, {
    SlideImages? images,
    this.fonts = const FontChoice(),
  }) : _images = images ?? SlideImages();

  /// Reads the PowerPoint at [path] (parsed away from the screen's thread).
  /// Throws a `SlideFileException` when it cannot be shown.
  static Future<SlideDeck> open(
    String path, {
    Future<Uint8List> Function(String path)? read,
    FontChoice fonts = const FontChoice(),
  }) async {
    final bytes = await (read ?? (p) => File(p).readAsBytes())(path);
    final deck = await Isolate.run(() => parsePptx(bytes));
    return SlideDeck.of(deck, fonts: fonts);
  }

  final Deck deck;
  final FontChoice fonts;
  final SlideImages _images;

  @override
  late final List<ui.Size> pageSizes = List.filled(
    deck.slides.length,
    ui.Size(deck.size.width / 12700, deck.size.height / 12700),
  );

  @override
  Future<ui.Image> renderPage(
    int index,
    int pixelWidth, {
    ui.Rect? part,
  }) async {
    final pxPerEmu = pixelWidth / deck.size.width;
    final fullHeight = (deck.size.height * pxPerEmu).round();
    await _images.prepare(deck, index, pxPerEmu);
    // Pictures of other slides are let go: the page cache keeps the slides.
    _images.keepOnly(picturesOf(deck.slides[index]));
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    var (w, h) = (pixelWidth, fullHeight);
    if (part != null) {
      w = (part.width * pixelWidth).round();
      h = (part.height * fullHeight).round();
      canvas.translate(-part.left * pixelWidth, -part.top * fullHeight);
    }
    paintSlide(canvas, deck, index, pxPerEmu, _images, fonts: fonts);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(math.max(1, w), math.max(1, h));
    } finally {
      picture.dispose();
    }
  }

  @override
  Future<void> dispose() async => _images.dispose();
}
