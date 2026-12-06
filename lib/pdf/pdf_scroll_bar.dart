import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'pdf_session.dart';

/// A scroll bar for a PDF's pages (the pane zooms and moves freely, so it is
/// not a list with a built-in one). Drag the thumb to move through the PDF; a
/// bubble names the page meanwhile. Tap the track to jump there. It is thin at
/// rest, so it takes as little of the page as possible: only the thumb (44 px
/// wide to touch) and a 24 px strip along the edge take touches; writing next
/// to it works as anywhere else.
class PdfScrollBar extends StatefulWidget {
  const PdfScrollBar({
    super.key,
    required this.session,
    required this.paneHeight,
    required this.margin,
    this.onTouched,
  });

  final PdfSession session;

  /// The height of the pane the PDF is shown in.
  final double paneHeight;

  /// Room left above the first page and below the last, in screen pixels.
  final double margin;

  /// The pane was touched (it becomes the side the tools work on).
  final VoidCallback? onTouched;

  static const double width = 44, strip = 24, minThumb = 48;

  @override
  State<PdfScrollBar> createState() => _PdfScrollBarState();
}

class _PdfScrollBarState extends State<PdfScrollBar> {
  bool _dragging = false;
  double _trackHeight = 0;

  double get _paneHeight => widget.paneHeight;

  /// The page-unit range the top of the view moves through.
  (double, double) _range() {
    final view = widget.session.viewport;
    final m = widget.margin / view.scale;
    final height = widget.session.layout.bounds.height;
    final seen = _paneHeight / view.scale;
    return (-m, math.max(-m, height - seen + m));
  }

  double _thumbLength() {
    final view = widget.session.viewport;
    final (low, high) = _range();
    final seen = _paneHeight / view.scale;
    final share = seen / (high - low + seen);
    return (_trackHeight * share).clamp(
      math.min(PdfScrollBar.minThumb, _trackHeight),
      _trackHeight,
    );
  }

  /// Where the view is, from 0 (first page at the top) to 1 (last page).
  double _fraction() {
    final (low, high) = _range();
    if (high <= low) return 0;
    final top = widget.session.viewport.toPage(Offset.zero).dy;
    return ((top - low) / (high - low)).clamp(0.0, 1.0);
  }

  void _moveTo(double fraction) {
    final view = widget.session.viewport;
    final (low, high) = _range();
    final top = low + (high - low) * fraction.clamp(0.0, 1.0);
    view.setView(view.scale, Offset(view.offset.dx, -top * view.scale));
  }

  void _dragBy(double dy) {
    final room = _trackHeight - _thumbLength();
    if (room <= 0) return;
    _moveTo(_fraction() + dy / room);
  }

  void _jumpTo(double y) {
    final length = _thumbLength(), room = _trackHeight - length;
    if (room <= 0) return;
    _moveTo((y - length / 2) / room);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _trackHeight = box.maxHeight;
      return ListenableBuilder(
        listenable: widget.session.viewport,
        builder: (context, _) {
          final (low, high) = _range();
          if (high - low < 1) return const SizedBox.shrink();
          final length = _thumbLength();
          final top = (_trackHeight - length) * _fraction();
          final thick = _dragging ? 10.0 : 6.0;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                key: const ValueKey('pdf-scroll-track'),
                right: 0,
                top: 0,
                bottom: 0,
                width: PdfScrollBar.strip,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) {
                    widget.onTouched?.call();
                    _jumpTo(d.localPosition.dy);
                  },
                ),
              ),
              Positioned(
                key: const ValueKey('pdf-scroll-thumb'),
                right: 0,
                top: top,
                height: length,
                width: PdfScrollBar.width,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) {
                    widget.onTouched?.call();
                    setState(() => _dragging = true);
                  },
                  onVerticalDragUpdate: (d) => _dragBy(d.delta.dy),
                  onVerticalDragEnd: (_) => setState(() => _dragging = false),
                  onVerticalDragCancel: () => setState(() => _dragging = false),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: thick,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: Color(_dragging ? 0xB3202124 : 0x73202124),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
                ),
              ),
              if (_dragging)
                Positioned(
                  key: const ValueKey('pdf-scroll-bubble'),
                  right: PdfScrollBar.width + 4,
                  top: top + length / 2 - 18,
                  child: _Bubble('Page ${_pageInView() + 1}'),
                ),
            ],
          );
        },
      );
    },
  );

  int _pageInView() {
    final view = widget.session.viewport;
    final middle = view.toPage(Offset(0, _paneHeight / 2)).dy;
    return widget.session.layout.pageAt(middle);
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xE6202124),
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
