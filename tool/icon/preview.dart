// Renders design/icon/preview.png: the icon as launchers show it, for checking by eye.
//   dart run tool/icon/preview.dart
// Row 1: Android adaptive icon under a circle and a squircle mask, the themed
//        (monochrome) icon tinted on a dark wallpaper, the macOS/Windows tile.
// Row 2: the same at phone sizes (96, 48 px) next to each other.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

img.Image load(String p) =>
    img.decodePng(File('design/icon/$p').readAsBytesSync())!;

img.Image masked(
  img.Image bg,
  img.Image fg,
  double Function(double x, double y) inside,
) {
  final out = img.Image(width: 1024, height: 1024, numChannels: 4);
  img.fill(out, color: img.ColorRgba8(40, 44, 52, 255));
  final layer = img.Image.from(bg);
  img.compositeImage(layer, fg);
  for (var y = 0; y < 1024; y++) {
    for (var x = 0; x < 1024; x++) {
      final a = inside(x + 0.5, y + 0.5).clamp(0.0, 1.0);
      if (a == 0) continue;
      final s = layer.getPixel(x, y), d = out.getPixel(x, y);
      out.setPixelRgba(
        x,
        y,
        (s.r * a + d.r * (1 - a)).round(),
        (s.g * a + d.g * (1 - a)).round(),
        (s.b * a + d.b * (1 - a)).round(),
        255,
      );
    }
  }
  return out;
}

void main() {
  final bg = load('icon-background.png'), fg = load('icon-foreground.png');
  final mono = load('icon-monochrome.png'), tile = load('icon-rounded.png');
  // Launchers show the middle 72/108 of the adaptive layers.
  img.Image crop(img.Image i) => img.copyResize(
    img.copyCrop(i, x: 171, y: 171, width: 682, height: 682),
    width: 1024,
    height: 1024,
    interpolation: img.Interpolation.average,
  );
  final cbg = crop(bg), cfg = crop(fg), cmono = crop(mono);
  final circle = masked(
    cbg,
    cfg,
    (x, y) => 512 - math.sqrt(math.pow(x - 512, 2) + math.pow(y - 512, 2)),
  );
  final squircle = masked(cbg, cfg, (x, y) {
    final nx = (x - 512).abs() / 512, ny = (y - 512).abs() / 512;
    return (1 - math.pow(math.pow(nx, 4) + math.pow(ny, 4), 0.25)) * 512;
  });
  final tint = img.Image(width: 1024, height: 1024, numChannels: 4);
  img.fill(tint, color: img.ColorRgba8(0x2C, 0x3A, 0x55, 255));
  final themed = masked(
    tint,
    img.Image(width: 1024, height: 1024, numChannels: 4),
    (x, y) => 512 - math.sqrt(math.pow(x - 512, 2) + math.pow(y - 512, 2)),
  );
  for (var y = 0; y < 1024; y++) {
    for (var x = 0; x < 1024; x++) {
      final a = cmono.getPixel(x, y).a / 255;
      final d = themed.getPixel(x, y);
      if (a > 0 && d.r != 40) {
        themed.setPixelRgba(
          x,
          y,
          (0xC9 * a + d.r * (1 - a)).round(),
          (0xDD * a + d.g * (1 - a)).round(),
          (0xFF * a + d.b * (1 - a)).round(),
          255,
        );
      }
    }
  }
  final darkTile = img.Image(width: 1024, height: 1024, numChannels: 4);
  img.fill(darkTile, color: img.ColorRgba8(40, 44, 52, 255));
  img.compositeImage(darkTile, tile);

  final sheet = img.Image(
    width: 4 * 256 + 5 * 16,
    height: 256 + 96 + 3 * 16,
    numChannels: 4,
  );
  img.fill(sheet, color: img.ColorRgba8(40, 44, 52, 255));
  final row = [circle, squircle, themed, darkTile];
  for (var i = 0; i < row.length; i++) {
    final small = img.copyResize(
      row[i],
      width: 256,
      height: 256,
      interpolation: img.Interpolation.average,
    );
    img.compositeImage(sheet, small, dstX: 16 + i * 272, dstY: 16);
    for (final (j, px) in [(0, 96), (1, 48)]) {
      final tiny = img.copyResize(
        row[i],
        width: px,
        height: px,
        interpolation: img.Interpolation.average,
      );
      img.compositeImage(sheet, tiny, dstX: 16 + i * 272 + j * 112, dstY: 288);
    }
  }
  File('design/icon/preview.png').writeAsBytesSync(img.encodePng(sheet));
  stdout.writeln('wrote design/icon/preview.png');
}
