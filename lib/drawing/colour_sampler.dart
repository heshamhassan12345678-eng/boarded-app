import 'dart:ui' as ui;

import 'image_library.dart';
import 'item_painter.dart';
import 'items.dart';

/// The colour on the page near [at] (page coordinates), for the eyedropper.
///
/// Draws a small square of the page ([radius] page units around [at]) on
/// [background] and returns the pixel that differs most from the background, so
/// a tap near a thin line still picks the line.
Future<ui.Color> sampleColour(
  List<BoardItem> items,
  ui.Offset at, {
  double radius = 4,
  ImageLibrary? images,
  ui.Color background = const ui.Color(0xFFFFFFFF),
}) async {
  final size = (radius * 2).ceil() + 1;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(background, ui.BlendMode.src)
    ..translate(size / 2 - at.dx, size / 2 - at.dy);
  final area = ui.Rect.fromCircle(center: at, radius: radius * 2);
  for (final item in items) {
    if (item.bounds.overlaps(area)) paintItem(canvas, item, images: images);
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  if (data == null) return background;

  final br = (background.r * 255).round(), bg = (background.g * 255).round();
  final bb = (background.b * 255).round();
  var best = background;
  var bestDistance = 0;
  for (var i = 0; i < data.lengthInBytes; i += 4) {
    final r = data.getUint8(i),
        g = data.getUint8(i + 1),
        b = data.getUint8(i + 2);
    final d = (r - br) * (r - br) + (g - bg) * (g - bg) + (b - bb) * (b - bb);
    if (d > bestDistance) {
      bestDistance = d;
      best = ui.Color.fromARGB(255, r, g, b);
    }
  }
  return best;
}
