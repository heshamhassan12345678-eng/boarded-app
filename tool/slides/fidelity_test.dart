// How close Boarded draws the test decks to LibreOffice.
//
//   bash tool/slides/references.sh build/slides-reference
//   SLIDES_REFERENCE=build/slides-reference flutter test tool/slides/fidelity_test.dart
//
// Each slide is drawn at the reference's size with the app's real fonts, both
// are made grey and averaged over 4 x 4 blocks at 320 px wide, and the score is
// 1 - (mean difference). Below SLIDES_MINIMUM (see docs/perf.md, *Slides*) the
// test fails and writes both pictures side by side to SLIDES_COMPARE.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:boarded/slides/pptx_parser.dart';
import 'package:boarded/slides/slide_images.dart';
import 'package:boarded/slides/slide_painter.dart';
import 'package:boarded/slides/slide_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final String? _reference = Platform.environment['SLIDES_REFERENCE'];
final double _minimum =
    double.tryParse(Platform.environment['SLIDES_MINIMUM'] ?? '') ?? 0.85;
final String _compare =
    Platform.environment['SLIDES_COMPARE'] ?? 'build/slides-compare';

Future<void> _loadFonts() async {
  final families = {
    'Inter': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Noto Sans Arabic': [
      'NotoSansArabic-Regular.ttf',
      'NotoSansArabic-Bold.ttf',
    ],
    'Carlito': ['Carlito-Regular.ttf', 'Carlito-Bold.ttf'],
  };
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File('assets/fonts/$f');
      if (!file.existsSync()) continue;
      any = true;
      loader.addFont(file.readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    if (any) await loader.load();
  }
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

/// [image] at [width] px wide, grey, averaged over 4 x 4 blocks.
Future<List<double>> _grey(ui.Image image, int width) async {
  final height = (image.height * width / image.width).round();
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawImageRect(
    image,
    ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final small = await rec.endRecording().toImage(width, height);
  final rgba = (await small.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final out = <double>[];
  for (var by = 0; by + 4 <= height; by += 4) {
    for (var bx = 0; bx + 4 <= width; bx += 4) {
      var sum = 0.0;
      for (var y = by; y < by + 4; y++) {
        for (var x = bx; x < bx + 4; x++) {
          final i = (y * width + x) * 4;
          sum +=
              0.299 * rgba.getUint8(i) +
              0.587 * rgba.getUint8(i + 1) +
              0.114 * rgba.getUint8(i + 2);
        }
      }
      out.add(sum / 16);
    }
  }
  return out;
}

Future<void> _sideBySide(ui.Image a, ui.Image b, String path) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.drawImage(a, ui.Offset.zero, ui.Paint());
  c.drawImage(b, ui.Offset(a.width + 8.0, 0), ui.Paint());
  final both = await rec.endRecording().toImage(a.width * 2 + 8, a.height);
  final png = await both.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('Boarded draws the test decks close to LibreOffice', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await _loadFonts();
      final carlito = File('assets/fonts/Carlito-Regular.ttf').existsSync();
      final fonts = FontChoice(calibri: carlito ? 'Carlito' : 'Inter');
      final low = <String>[];
      final rows = <String>[];
      final decks =
          Directory('test/slides/data')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.pptx'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      for (final file in decks) {
        final name = file.uri.pathSegments.last.replaceAll('.pptx', '');
        final deck = parsePptx(file.readAsBytesSync());
        final refs =
            Directory(_reference!)
                .listSync()
                .whereType<File>()
                .where((f) => RegExp('/$name-\\d+\\.png\$').hasMatch(f.path))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));
        expect(refs, hasLength(deck.slides.length), reason: name);
        for (var i = 0; i < deck.slides.length; i++) {
          final ref = await _decode(refs[i].readAsBytesSync());
          final px = ref.width / deck.size.width;
          final images = SlideImages();
          await images.prepare(deck, i, px);
          final rec = ui.PictureRecorder();
          paintSlide(ui.Canvas(rec), deck, i, px, images, fonts: fonts);
          final ours = await rec.endRecording().toImage(ref.width, ref.height);
          images.dispose();
          final a = await _grey(ref, 320), b = await _grey(ours, 320);
          var diff = 0.0;
          for (var k = 0; k < a.length && k < b.length; k++) {
            diff += (a[k] - b[k]).abs();
          }
          final score = 1 - diff / a.length / 255;
          rows.add('$name ${i + 1}: ${score.toStringAsFixed(3)}');
          if (score < _minimum) {
            low.add('$name ${i + 1}');
            await _sideBySide(ref, ours, '$_compare/$name-${i + 1}.png');
          }
        }
      }
      // ignore: avoid_print
      print(rows.join('\n'));
      expect(low, isEmpty, reason: 'below $_minimum: $low');
    });
  }, skip: _reference == null);
}
