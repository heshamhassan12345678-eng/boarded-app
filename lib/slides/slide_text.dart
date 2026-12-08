import 'dart:ui';

import 'slide_model.dart';

/// Which bundled font draws a PowerPoint font.
class FontChoice {
  const FontChoice();
}

/// Draws [body] in [box] (slide units), where one unit is [px] device pixels.
void paintText(Canvas c, TextBody body, Rect box, double px, FontChoice fonts) {
  // Task 8.
}

/// A short grey label centred in [rect] (slide units), 12 device pixels tall.
void paintLabel(Canvas c, String label, Rect rect, double px) {
  final width = rect.width * px;
  if (width < 8) return;
  final builder =
      ParagraphBuilder(
          ParagraphStyle(textAlign: TextAlign.center, fontFamily: 'Inter'),
        )
        ..pushStyle(TextStyle(color: const Color(0xFF616161), fontSize: 12))
        ..addText(label);
  final paragraph = builder.build()..layout(ParagraphConstraints(width: width));
  c
    ..save()
    ..translate(rect.left, rect.top)
    ..scale(1 / px)
    ..drawParagraph(
      paragraph,
      Offset(0, (rect.height * px - paragraph.height) / 2),
    )
    ..restore();
}
