import 'package:material_ui/material_ui.dart';

import '../drawing/drawing_surface.dart';
import 'pdf_session.dart';

/// A PDF's pages under the notes: white pages with a soft edge, each drawn as
/// sharp as the zoom needs (a placeholder while it is drawn).
class PdfBackground extends ChangeNotifier implements SurfaceBackground {
  PdfBackground(this.session) {
    session.pages.addListener(notifyListeners);
  }

  final PdfSession session;

  @override
  void paint(Canvas canvas, Rect visible, double pixelsPerUnit) {
    final edge = Paint()
      ..color = const Color(0x22000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / pixelsPerUnit.clamp(0.1, 100);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final layout = session.layout;
    for (final i in layout.visible(visible.inflate(layout.gap))) {
      final rect = layout.pages[i];
      canvas.drawRect(rect, white);
      final image = session.pages.imageFor(i, rect.width * pixelsPerUnit);
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          rect,
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      canvas.drawRect(rect, edge);
    }
  }

  @override
  void dispose() {
    session.pages.removeListener(notifyListeners);
    super.dispose();
  }
}
