import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boarded/slides/slide_images.dart';
import 'package:boarded/slides/slide_model.dart';
import 'package:boarded/slides/slide_painter.dart';

/// A slide drawn [width] px wide, its pixels ready to read.
class Drawn {
  Drawn(this.image, this._rgba);

  final ui.Image image;
  final ByteData _rgba;

  ui.Color at(double x, double y) {
    final i = (y.round() * image.width + x.round()) * 4;
    return ui.Color.fromARGB(
      _rgba.getUint8(i + 3),
      _rgba.getUint8(i),
      _rgba.getUint8(i + 1),
      _rgba.getUint8(i + 2),
    );
  }
}

Future<Drawn> draw(Deck deck, {int slide = 0, int width = 200}) async {
  final pxPerEmu = width / deck.size.width;
  final images = SlideImages();
  await images.prepare(deck, slide, pxPerEmu);
  final rec = ui.PictureRecorder();
  paintSlide(ui.Canvas(rec), deck, slide, pxPerEmu, images);
  final height = (deck.size.height * pxPerEmu).round();
  final image = await rec.endRecording().toImage(width, height);
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return Drawn(image, rgba!);
}

/// A deck of one square slide 1828800 EMU (2 inches) a side.
Deck one(
  List<SlideElement> elements, {
  Fill? background,
  Map<String, Uint8List> images = const {},
}) => Deck(
  size: const ui.Size(1828800, 1828800),
  slides: [SlideModel(background: background, elements: elements)],
  images: images,
);

/// Whether [c] is within [tolerance] (0..255 per channel) of [argb].
bool near(ui.Color c, int argb, {int tolerance = 12}) {
  final w = ui.Color(argb);
  int ch(double v) => (v * 255).round();
  return (ch(c.r) - ch(w.r)).abs() <= tolerance &&
      (ch(c.g) - ch(w.g)).abs() <= tolerance &&
      (ch(c.b) - ch(w.b)).abs() <= tolerance;
}

/// A PNG of [w] x [h] in four coloured quadrants (TL, TR, BL, BR).
Future<Uint8List> quadrants(int w, int h, List<int> argb) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  for (var i = 0; i < 4; i++) {
    c.drawRect(
      ui.Rect.fromLTWH((i % 2) * w / 2, (i ~/ 2) * h / 2, w / 2, h / 2),
      ui.Paint()..color = ui.Color(argb[i]),
    );
  }
  final image = await rec.endRecording().toImage(w, h);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}
