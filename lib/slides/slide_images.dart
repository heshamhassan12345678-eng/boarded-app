import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'slide_model.dart';

/// The pictures [slide] draws (its own, its groups', its background).
Set<String> picturesOf(SlideModel slide) {
  final out = <String>{};
  void walk(List<SlideElement> elements) {
    for (final e in elements) {
      switch (e) {
        case PictureElement(:final image):
          out.add(image);
        case ShapeElement(fill: PictureFill(:final image)):
          out.add(image);
        case GroupElement(:final children):
          walk(children);
        default:
      }
    }
  }

  walk(slide.elements);
  if (slide.background case PictureFill(:final image)) out.add(image);
  return out;
}

/// Decodes [bytes] [width] pixels wide (never wider than the picture is).
typedef SlideImageDecoder = Future<ui.Image> Function(
  Uint8List bytes,
  int width,
);

/// A slide's pictures, decoded at the size they are drawn, so a 20-megapixel
/// photo shown small costs little memory. Each picture is kept at the largest
/// size asked for so far.
class SlideImages {
  SlideImages({SlideImageDecoder? decode}) : _decode = decode ?? decodeAt;

  final SlideImageDecoder _decode;
  final Map<String, ui.Image> _images = {};
  final Set<String> _broken = {};

  /// Decodes [bytes] [width] pixels wide, keeping its proportions.
  static Future<ui.Image> decodeAt(Uint8List bytes, int width) async {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: width,
      allowUpscaling: false,
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// The decoded picture [key], if it is ready.
  ui.Image? of(String key) => _images[key];

  /// Decodes the pictures of slide [index] for drawing at [pxPerEmu].
  Future<void> prepare(Deck deck, int index, double pxPerEmu) async {
    if (index < 0 || index >= deck.slides.length) return;
    final wanted = <String, double>{};
    void want(String key, double px, ui.Rect? crop) {
      final whole = px / math.max(0.01, crop?.width ?? 1);
      wanted[key] = math.max(wanted[key] ?? 0, whole);
    }

    void walk(List<SlideElement> elements, double scale) {
      for (final e in elements) {
        final w = e.box.width * scale;
        switch (e) {
          case PictureElement(:final image, :final crop):
            want(image, w, crop);
          case ShapeElement(fill: PictureFill(:final image, :final crop)):
            want(image, w, crop);
          case GroupElement(:final childBox, :final children):
            final s = childBox.width == 0 ? 1.0 : e.box.width / childBox.width;
            walk(children, scale * s);
          default:
        }
      }
    }

    final slide = deck.slides[index];
    walk(slide.elements, pxPerEmu);
    if (slide.background case PictureFill(:final image, :final crop)) {
      want(image, deck.size.width * pxPerEmu, crop);
    }
    for (final MapEntry(key: key, value: px) in wanted.entries) {
      final bytes = deck.images[key];
      if (bytes == null || _broken.contains(key)) continue;
      final width = math.max(1, px.ceil());
      final have = _images[key];
      if (have != null && have.width >= width) continue;
      try {
        final image = await _decode(bytes, width);
        _images.remove(key)?.dispose();
        _images[key] = image;
      } catch (_) {
        _broken.add(key); // not a picture Flutter can read: left out
      }
    }
  }

  /// Lets go of every picture but [keys].
  void keepOnly(Set<String> keys) {
    _images.removeWhere((key, image) {
      if (keys.contains(key)) return false;
      image.dispose();
      return true;
    });
  }

  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }
}
