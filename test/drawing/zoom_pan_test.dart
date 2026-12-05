import 'package:boarded/drawing/zoom_pan.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher near(Offset o) =>
    predicate<Offset>((v) => (v - o).distance < 1e-9, 'near $o');

void main() {
  test('screen and page points convert both ways', () {
    final v = ZoomPan(scale: 2, offset: const Offset(10, 20));
    expect(v.toPage(const Offset(30, 60)), const Offset(10, 20));
    expect(v.toScreen(const Offset(10, 20)), const Offset(30, 60));
  });

  test('zooming keeps the point under the fingers in place', () {
    final v = ZoomPan();
    const focal = Offset(200, 100);
    final under = v.toPage(focal);
    v.zoomAt(focal, 2);
    expect(v.scale, 2);
    expect(v.toScreen(under), near(focal));
  });

  test('zoom stays between 25% and 400%', () {
    final v = ZoomPan()..zoomAt(Offset.zero, 100);
    expect(v.scale, ZoomPan.maxScale);
    v.zoomAt(const Offset(50, 50), 0.0001);
    expect(v.scale, ZoomPan.minScale);
  });

  test('reset goes back to 100% around the given centre', () {
    final v = ZoomPan()
      ..zoomAt(const Offset(80, 80), 3)
      ..panBy(const Offset(15, -40));
    const centre = Offset(400, 300);
    final under = v.toPage(centre);
    v.resetZoom(centre);
    expect(v.scale, 1);
    expect(v.toScreen(under), near(centre));
  });

  test('notifies on change, not on no-ops', () {
    final v = ZoomPan();
    var n = 0;
    v.addListener(() => n++);
    v
      ..panBy(Offset.zero)
      ..zoomAt(Offset.zero, 1)
      ..panBy(const Offset(1, 0));
    expect(n, 1);
  });
}
