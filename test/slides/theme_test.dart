import 'dart:ui' show Color;

import 'package:boarded/slides/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const a = 'http://schemas.openxmlformats.org/drawingml/2006/main';

/// The Office 2007 colours (python-pptx's default theme).
final office = ColorContext(
  scheme: {
    'dk1': const Color(0xFF000000),
    'lt1': const Color(0xFFFFFFFF),
    'dk2': const Color(0xFF1F497D),
    'lt2': const Color(0xFFEEECE1),
    'accent1': const Color(0xFF4F81BD),
  },
  map: const {'bg1': 'lt1', 'tx1': 'dk1', 'bg2': 'lt2', 'tx2': 'dk2'},
);

Color colour(String xml, [ColorContext? ctx]) => resolveColor(
  XmlDocument.parse('<r xmlns:a="$a">$xml</r>').rootElement.childElements.first,
  ctx ?? office,
)!;

Matcher near(int argb) => predicate<Color>((c) {
  int ch(double v) => (v * 255).round();
  final want = Color(argb);
  return (ch(c.r) - ch(want.r)).abs() <= 1 &&
      (ch(c.g) - ch(want.g)).abs() <= 1 &&
      (ch(c.b) - ch(want.b)).abs() <= 1 &&
      (ch(c.a) - ch(want.a)).abs() <= 1;
}, 'within 1 of ${argb.toRadixString(16)}');

void main() {
  test('darker and lighter theme colours match PowerPoint swatches', () {
    // PowerPoint 2007 "Blue, Accent 1": Darker 25%, Lighter 40%.
    expect(
      colour(
        '<a:schemeClr val="accent1"><a:lumMod val="75000"/></a:schemeClr>',
      ),
      near(0xFF376092),
    );
    expect(
      colour(
        '<a:schemeClr val="accent1"><a:lumMod val="60000"/>'
        '<a:lumOff val="40000"/></a:schemeClr>',
      ),
      near(0xFF95B3D7),
    );
    // PowerPoint 2013+ "Blue, Accent 1, Darker 25%".
    expect(
      colour('<a:srgbClr val="4472C4"><a:lumMod val="75000"/></a:srgbClr>'),
      near(0xFF2F5597),
    );
  });

  test('bg1 and tx1 go through the colour map', () {
    expect(colour('<a:schemeClr val="bg1"/>'), near(0xFFFFFFFF));
    expect(colour('<a:schemeClr val="tx1"/>'), near(0xFF000000));
    expect(colour('<a:schemeClr val="tx2"/>'), near(0xFF1F497D));
  });

  test('every way of writing a colour', () {
    expect(colour('<a:srgbClr val="ff0000"/>'), near(0xFFFF0000));
    expect(
      colour('<a:sysClr val="windowText" lastClr="123456"/>'),
      near(0xFF123456),
    );
    expect(colour('<a:prstClr val="red"/>'), near(0xFFFF0000));
    expect(
      colour('<a:hslClr hue="0" sat="100000" lum="50000"/>'),
      near(0xFFFF0000),
    );
    expect(colour('<a:scrgbClr r="100000" g="0" b="0"/>'), near(0xFFFF0000));
    expect(
      colour('<a:srgbClr val="0000FF"><a:alpha val="50000"/></a:srgbClr>'),
      near(0x800000FF),
    );
  });

  test('shade darkens towards black, tint lightens towards white', () {
    expect(
      colour('<a:srgbClr val="4F81BD"><a:shade val="100000"/></a:srgbClr>'),
      near(0xFF4F81BD),
    );
    expect(
      colour('<a:srgbClr val="4F81BD"><a:shade val="0"/></a:srgbClr>'),
      near(0xFF000000),
    );
    expect(
      colour('<a:srgbClr val="4F81BD"><a:tint val="0"/></a:srgbClr>'),
      near(0xFFFFFFFF),
    );
    final half = colour(
      '<a:srgbClr val="FF0000"><a:shade val="50000"/></a:srgbClr>',
    );
    expect(half.g, 0);
    expect(half.r, inExclusiveRange(0.5, 0.8));
  });

  test('phClr is the colour a style reference brings', () {
    expect(
      colour(
        '<a:schemeClr val="phClr"/>',
        office.withPlaceholder(const Color(0xFF00FF00)),
      ),
      near(0xFF00FF00),
    );
  });
}
