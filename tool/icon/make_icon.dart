// Builds the app icon from the hand-made original (design/icon/original.png).
//
//   dart run tool/icon/make_icon.dart
//   dart run flutter_launcher_icons        # Android, iOS and macOS icon files
// (this script writes the Windows .ico and the Linux PNGs itself).
//
// Keeps the original's idea, colours and lettering ("Boarded" written across a
// white board on blue) and fixes what made it hard to use as an app icon:
//  * the word ran off the board; it now sits inside it, at the original angle,
//  * nothing important near the edges, so Android's round masks and the macOS
//    rounded square do not cut anything off,
//  * the board looks like a whiteboard: frame, shadow, a tray with a marker.
//
// The lettering is not retyped: it is lifted from the original image. Each pixel
// is unmixed from the background it was drawn on (white board or blue), giving
// clean anti-aliased edges at any size.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

const int size = 1024;

// Colours: the original's blue (#004AAD) as a gentle top-to-bottom gradient.
const _bgTop = (0x0B, 0x5A, 0xC8);
const _bgBottom = (0x00, 0x43, 0xA0);
const _frame = (0xDC, 0xE3, 0xEC);
const _boardColour = (0xFF, 0xFF, 0xFF);
const _trayColour = (0xC3, 0xCD, 0xDA);
const _trayShade = (0xA9, 0xB5, 0xC6);
const _markerBody = (0xE3, 0xE8, 0xEF);
const _markerCap = (0xE5, 0x39, 0x35);
const _ink = (0x15, 0x18, 0x1D);

/// Premultiplied RGBA canvas with values 0..1.
class Canvas {
  Canvas(this.w, this.h) : px = Float32List(w * h * 4);
  final int w, h;
  final Float32List px;

  void over(int x, int y, (int, int, int) c, double a) {
    if (a <= 0) return;
    final i = (y * w + x) * 4, k = 1 - a;
    px[i] = c.$1 / 255 * a + px[i] * k;
    px[i + 1] = c.$2 / 255 * a + px[i + 1] * k;
    px[i + 2] = c.$3 / 255 * a + px[i + 2] * k;
    px[i + 3] = a + px[i + 3] * k;
  }

  img.Image toImage({bool opaque = false}) {
    final out = img.Image(width: w, height: h, numChannels: 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4, a = px[i + 3];
        int ch(double v) => (a > 0 ? v / a * 255 : 0).round().clamp(0, 255);
        out.setPixelRgba(
          x,
          y,
          ch(px[i]),
          ch(px[i + 1]),
          ch(px[i + 2]),
          opaque ? 255 : (a * 255).round(),
        );
      }
    }
    return out;
  }
}

/// Maps the 1024×1024 design onto a canvas: canvas = design * scale + offset.
class Place {
  const Place(this.scale, this.dx, this.dy);
  final double scale, dx, dy;
}

double _sdRoundRect(double x, double y, List<double> r, double rad) {
  final cx = (r[0] + r[2]) / 2, cy = (r[1] + r[3]) / 2;
  final qx = (x - cx).abs() - ((r[2] - r[0]) / 2 - rad);
  final qy = (y - cy).abs() - ((r[3] - r[1]) / 2 - rad);
  final ox = math.max(qx, 0.0), oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0.0) - rad;
}

double _sdCapsule(
  double x,
  double y,
  double ax,
  double ay,
  double bx,
  double by,
  double r,
) {
  final pax = x - ax, pay = y - ay, bax = bx - ax, bay = by - ay;
  final t = ((pax * bax + pay * bay) / (bax * bax + bay * bay)).clamp(0.0, 1.0);
  final dx = pax - bax * t, dy = pay - bay * t;
  return math.sqrt(dx * dx + dy * dy) - r;
}

double _smoothstep(double e0, double e1, double v) {
  final t = ((v - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

typedef Sdf = double Function(double x, double y);

/// Fills a shape given by its distance function (design units), anti-aliased,
/// or as a soft shadow when [blur] > 0 (canvas pixels).
void fillShape(
  Canvas c,
  Place p,
  Sdf sdf,
  (int, int, int) colour, {
  double opacity = 1,
  double blur = 0,
  double shiftY = 0,
  Sdf? clip,
}) {
  for (var y = 0; y < c.h; y++) {
    for (var x = 0; x < c.w; x++) {
      final dx = (x + 0.5 - p.dx) / p.scale, dy = (y + 0.5 - p.dy) / p.scale;
      final d = sdf(dx, dy - shiftY) * p.scale;
      if (blur == 0 && d > 1) continue;
      var a = blur > 0
          ? 1 - _smoothstep(-blur, blur, d)
          : (0.5 - d).clamp(0.0, 1.0);
      if (clip != null) a *= (0.5 - clip(dx, dy) * p.scale).clamp(0.0, 1.0);
      c.over(x, y, colour, a * opacity);
    }
  }
}

void fillGradient(Canvas c, Place p, {Sdf? clip}) {
  for (var y = 0; y < c.h; y++) {
    final t = ((y + 0.5 - p.dy) / p.scale / size).clamp(0.0, 1.0);
    final col = (
      (_bgTop.$1 + (_bgBottom.$1 - _bgTop.$1) * t).round(),
      (_bgTop.$2 + (_bgBottom.$2 - _bgTop.$2) * t).round(),
      (_bgTop.$3 + (_bgBottom.$3 - _bgTop.$3) * t).round(),
    );
    for (var x = 0; x < c.w; x++) {
      var a = 1.0;
      if (clip != null) {
        a =
            (0.5 -
                    clip(
                          (x + 0.5 - p.dx) / p.scale,
                          (y + 0.5 - p.dy) / p.scale,
                        ) *
                        p.scale)
                .clamp(0.0, 1.0);
      }
      c.over(x, y, col, a);
    }
  }
}

/// The lettering of the original as alpha (0..1), with its bounding box.
class Lettering {
  Lettering(this.w, this.h, this.alpha, this.box);
  final int w, h;
  final Float32List alpha;
  final List<double> box; // x0, y0, x1, y1 in source pixels

  factory Lettering.from(img.Image src) {
    final w = src.width, h = src.height, alpha = Float32List(w * h);
    double x0 = w.toDouble(), y0 = h.toDouble(), x1 = 0, y1 = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = src.getPixel(x, y);
        final r = p.r.toDouble(), b = p.b.toDouble();
        // Each pixel mixes black ink, the white board and the blue (0, 74, 173):
        //   P = white * share + blue * blueShare (black adds nothing).
        // Red gives the white share (blue has no red); the blue channel then gives
        // the blue share. Board edges (white blended with blue) come out as no ink.
        final whiteShare = r / 255, blueShare = (b - r) / 173;
        final v = (1 - whiteShare - blueShare).clamp(0.0, 1.0);
        alpha[y * w + x] = v;
        if (v > 0.5) {
          x0 = math.min(x0, x.toDouble());
          y0 = math.min(y0, y.toDouble());
          x1 = math.max(x1, x + 1.0);
          y1 = math.max(y1, y + 1.0);
        }
      }
    }
    return Lettering(w, h, alpha, [x0, y0, x1, y1]);
  }

  double sample(double x, double y) {
    if (x < 0 || y < 0 || x >= w - 1 || y >= h - 1) return 0;
    final ix = x.floor(), iy = y.floor(), fx = x - ix, fy = y - iy;
    double at(int xx, int yy) => alpha[yy * w + xx];
    return (at(ix, iy) * (1 - fx) + at(ix + 1, iy) * fx) * (1 - fy) +
        (at(ix, iy + 1) * (1 - fx) + at(ix + 1, iy + 1) * fx) * fy;
  }
}

// The design, in 1024×1024 units.
const _boardFrame = [112.0, 196.0, 912.0, 764.0];
const _boardFace = [134.0, 218.0, 890.0, 742.0];
const _trayRect = [168.0, 756.0, 856.0, 790.0];
const _writeArea = [200.0, 270.0, 824.0, 690.0]; // where the word may go

double _board(double x, double y) => _sdRoundRect(x, y, _boardFrame, 58);
double _face(double x, double y) => _sdRoundRect(x, y, _boardFace, 38);
double _tray(double x, double y) => _sdRoundRect(x, y, _trayRect, 18);
double _markerCapShape(double x, double y) =>
    _sdCapsule(x, y, 604, 744, 650, 744, 14);
double _markerBodyShape(double x, double y) =>
    _sdCapsule(x, y, 636, 744, 790, 744, 14);
double _silhouette(double x, double y) => [
  _board(x, y),
  _tray(x, y),
  _markerCapShape(x, y),
  _markerBodyShape(x, y),
].reduce(math.min);

/// Draws the board, tray, marker and lettering at [p].
void drawContent(
  Canvas c,
  Place p,
  Lettering text, {
  Sdf? clip,
  bool shadow = true,
}) {
  if (shadow) {
    fillShape(
      c,
      p,
      _board,
      (0x00, 0x16, 0x45),
      opacity: 0.45,
      blur: 30 * p.scale,
      shiftY: 22,
      clip: clip,
    );
  }
  fillShape(c, p, _board, _frame, clip: clip);
  fillShape(c, p, _face, _boardColour, clip: clip);
  fillShape(c, p, _tray, _trayColour, clip: clip);
  fillShape(
    c,
    p,
    (x, y) => math.max(_tray(x, y), 774 - y),
    _trayShade,
    clip: clip,
  );
  fillShape(c, p, _markerBodyShape, _markerBody, clip: clip);
  fillShape(c, p, _markerCapShape, _markerCap, clip: clip);
  drawLettering(c, p, text, clip: clip);
}

void drawLettering(
  Canvas c,
  Place p,
  Lettering text, {
  Sdf? clip,
  bool erase = false,
}) {
  final b = text.box, bw = b[2] - b[0], bh = b[3] - b[1];
  final aw = _writeArea[2] - _writeArea[0], ah = _writeArea[3] - _writeArea[1];
  final k = math.min(aw / bw, ah / bh); // design units per source pixel
  final ox = (_writeArea[0] + _writeArea[2]) / 2 - (b[0] + bw / 2) * k;
  final oy = (_writeArea[1] + _writeArea[3]) / 2 - (b[1] + bh / 2) * k;
  final x0 = (_writeArea[0] * p.scale + p.dx).floor(),
      x1 = (_writeArea[2] * p.scale + p.dx).ceil();
  final y0 = (_writeArea[1] * p.scale + p.dy).floor(),
      y1 = (_writeArea[3] * p.scale + p.dy).ceil();
  const n =
      3; // 3×3 samples per pixel: the source is ~2.5× larger than the target
  for (var y = math.max(y0, 0); y < math.min(y1, c.h); y++) {
    for (var x = math.max(x0, 0); x < math.min(x1, c.w); x++) {
      var sum = 0.0;
      for (var sy = 0; sy < n; sy++) {
        for (var sx = 0; sx < n; sx++) {
          final dx = (x + (sx + 0.5) / n - p.dx) / p.scale,
              dy = (y + (sy + 0.5) / n - p.dy) / p.scale;
          sum += text.sample((dx - ox) / k, (dy - oy) / k);
        }
      }
      var a = sum / (n * n);
      if (clip != null) {
        a *=
            (0.5 -
                    clip(
                          (x + 0.5 - p.dx) / p.scale,
                          (y + 0.5 - p.dy) / p.scale,
                        ) *
                        p.scale)
                .clamp(0.0, 1.0);
      }
      if (erase) {
        final i = (y * c.w + x) * 4;
        for (var j = 0; j < 4; j++) {
          c.px[i + j] *= 1 - a;
        }
      } else {
        c.over(x, y, _ink, a);
      }
    }
  }
}

void save(img.Image image, String path) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(image));
  stdout.writeln('wrote $path');
}

void main(List<String> args) {
  final source = args.isNotEmpty ? args.first : 'design/icon/original.png';
  final text = Lettering.from(img.decodePng(File(source).readAsBytesSync())!);
  stdout.writeln('lettering box in the original: ${text.box}');
  const full = Place(1, 0, 0);

  // 1. Full square, no transparency: iOS (the system rounds the corners).
  final square = Canvas(size, size);
  fillGradient(square, full);
  drawContent(square, full, text);
  save(square.toImage(opaque: true), 'design/icon/icon.png');

  // 2. Rounded tile with a shadow, Big Sur layout (824 px tile on a 1024 canvas):
  //    macOS, Windows and Linux.
  final tile = Canvas(size, size);
  const t = Place(824 / size, 100, 100);
  double tileShape(double x, double y) =>
      _sdRoundRect(x, y, [0, 0, 1024, 1024], 225);
  fillShape(tile, t, tileShape, (0, 0, 0), opacity: 0.30, blur: 18, shiftY: 14);
  fillGradient(tile, t, clip: tileShape);
  drawContent(tile, t, text, clip: tileShape);
  save(tile.toImage(), 'design/icon/icon-rounded.png');

  // 3. Android adaptive icon: background layer and a foreground that stays inside the
  //    safe circle (radius 313 px of 1024), so every launcher mask shows all of it.
  final bg = Canvas(size, size);
  fillGradient(bg, full);
  save(bg.toImage(opaque: true), 'design/icon/icon-background.png');
  final fg = Canvas(size, size);
  const s = 0.62; // half-diagonal of the board group: 310 px, inside the 313 px safe circle
  const f = Place(s, 512 - 512 * s, 512 - 492 * s);
  drawContent(fg, f, text);
  save(fg.toImage(), 'design/icon/icon-foreground.png');

  // 4. Android 13+ themed icon: one-colour silhouette with the word cut out.
  final mono = Canvas(size, size);
  fillShape(mono, f, _silhouette, (255, 255, 255));
  drawLettering(mono, f, text, erase: true);
  save(mono.toImage(), 'design/icon/icon-monochrome.png');

  // 5. Windows icon with every size Windows asks for (title bar 16, taskbar 24-48, ...);
  //    a single 256 px image would be blurred when Windows shrinks it.
  final tileImage = tile.toImage();
  img.Image sized(int px) => img.copyResize(
    tileImage,
    width: px,
    height: px,
    interpolation: img.Interpolation.average,
  );
  final ico = sized(256);
  for (final px in [16, 20, 24, 32, 40, 48, 64, 128]) {
    ico.addFrame(sized(px));
  }
  File('windows/runner/resources/app_icon.ico')
      .writeAsBytesSync(img.encodeIco(ico));
  stdout.writeln('wrote windows/runner/resources/app_icon.ico');

  // 6. Linux menu icons.
  for (final px in [64, 128, 256, 512]) {
    save(sized(px), 'packaging/linux/icons/$px.png');
  }
}
